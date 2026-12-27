package com.cbv.filehub

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.util.concurrent.Executors

internal object MobileWhisper {
    init { System.loadLibrary("cb_subtitles") }
    external fun load(path: ByteArray): Long
    external fun recognize(handle: Long, audio: FloatArray, language: ByteArray,
                           start: Int, translate: Boolean): ByteArray?
    external fun cancel(handle: Long)
    external fun free(handle: Long)
}

/** The main thread owns the session map. The serial executor owns context
 * allocation, inference and release. Only the atomic abort flag crosses threads. */
class MobileSubtitlePlugin : FlutterPlugin {
    private class Session {
        val translation = SubtitleTranslation()
        @Volatile var cancelled = false
        @Volatile var handle = 0L
        fun cancel() {
            cancelled = true
            translation.close()
            val current = handle
            if (current != 0L) MobileWhisper.cancel(current)
        }
        fun close() {
            if (handle != 0L) MobileWhisper.free(handle)
            handle = 0
        }
    }
    private val sessions = mutableMapOf<String, Session>()
    private val main = Handler(Looper.getMainLooper())
    private val queue = Executors.newSingleThreadExecutor()
    private lateinit var channel: MethodChannel
    private lateinit var packProgress: MethodChannel

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val context = binding.applicationContext
        // Querying DownloadManager is a blocking IPC. Keep it off both the
        // platform thread and the serial Whisper inference queue.
        val messenger = binding.binaryMessenger
        packProgress = MethodChannel(
            messenger, "cb_file_manager/translation_progress",
            StandardMethodCodec.INSTANCE, messenger.makeBackgroundTaskQueue()
        )
        packProgress.setMethodCallHandler { call, result ->
            if (call.method != "progress") return@setMethodCallHandler result.notImplemented()
            val codes = call.argument<List<String>>("languages").orEmpty()
            try {
                result.success(TranslationPackProgress.read(context, codes))
            } catch (_: RuntimeException) {
                // Some devices disable access to the download provider.
                result.success(emptyMap<String, Double>())
            }
        }
        channel = MethodChannel(binding.binaryMessenger, "cb_file_manager/mobile_subtitles")
        channel.setMethodCallHandler { call, result ->
            if (SubtitleTranslation.manage(call, result)) return@setMethodCallHandler
            val id = call.argument<String>("id")!!
            val session = when (call.method) {
                "open" -> Session().also { sessions.put(id, it)?.let { old ->
                    old.cancel()
                    queue.execute { old.close() }
                } }
                "close" -> sessions.remove(id)?.also { it.cancel() }
                "transcribe", "translateCue" -> sessions[id]
                else -> return@setMethodCallHandler result.notImplemented()
            }
            if (session == null) {
                if (call.method == "close") result.success(null)
                else result.error("closed", "Subtitle session closed", null)
                return@setMethodCallHandler
            }
            if (call.method == "translateCue") {
                session.translation.translate(call, result)
                return@setMethodCallHandler
            }
            queue.execute {
                try {
                    val value: Any? = when (call.method) {
                        "open" -> {
                            check(!session.cancelled)
                            session.handle = MobileWhisper.load(call.argument<String>("model")!!.toByteArray())
                            check(session.handle != 0L) { "Unable to load Whisper model" }
                            null
                        }
                        "close" -> { session.close(); null }
                        else -> {
                            check(!session.cancelled && session.handle != 0L)
                            val start = call.argument<Int>("start_ms")!!
                            val audio = SubtitleAudio.read(context, call.argument<String>("source")!!,
                                call.argument<Int>("audio_track")!!, start, call.argument<Int>("duration_ms")!!) {
                                session.cancelled
                            }
                            MobileWhisper.recognize(session.handle, audio,
                                call.argument<String>("language")!!.toByteArray(), start,
                                call.argument<Boolean>("translate") == true) ?: error("Whisper failed or cancelled")
                        }
                    }
                    main.post { result.success(value) }
                } catch (e: Exception) {
                    main.post { result.error("subtitle", e.message, null) }
                } catch (e: LinkageError) {
                    main.post { result.error("runtime", e.message, null) }
                }
            }
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        packProgress.setMethodCallHandler(null)
        channel.setMethodCallHandler(null)
        sessions.values.forEach { it.cancel(); queue.execute { it.close() } }
        sessions.clear()
        queue.shutdown()
    }
}
