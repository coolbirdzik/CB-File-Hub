package com.cbv.filehub.vr

import android.app.Activity
import android.app.PendingIntent
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Surface
import android.view.WindowManager
import android.window.OnBackInvokedDispatcher
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.exoplayer.ExoPlayer
import com.cbv.filehub.MainActivity
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Immersive (OpenXR) video player for Meta Quest, launched from the 2D panel
 * by [com.cbv.filehub.QuestBridge]. ExoPlayer decodes into a Surface owned by
 * the OpenXR runtime; native/vr_player.cpp maps it onto a sphere (180/360) or
 * per-eye quads (flat 3D). See docs/features/13-meta-quest.md.
 *
 * Runs in its own `:vr` process and task, so returning to the panel goes
 * through Home with `extra_launch_in_home_pending_intent` (Meta hybrid apps).
 */
class VrVideoActivity : Activity() {
    companion object {
        private const val TAG = "VrVideoActivity"

        const val EXTRA_SOURCE = "source"
        const val EXTRA_SOURCE_TYPE = "sourceType" // "file" | "content" | "url"
        const val EXTRA_PROJECTION = "projection" // 0 flat, 1 180, 2 360
        const val EXTRA_STEREO = "stereo" // 0 mono, 1 side-by-side, 2 top-bottom
        const val EXTRA_POSITION_MS = "positionMs"

        // Must match InputEvent in vr_player.cpp.
        private const val INPUT_TOGGLE_PLAY = 1
        private const val INPUT_EXIT = 2
        private const val INPUT_SEEK_FORWARD = 3
        private const val INPUT_SEEK_BACK = 4
        private const val INPUT_CYCLE_STEREO = 5

        private const val SEEK_STEP_MS = 10_000L

        init {
            System.loadLibrary("cb_vr_player")
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private val destroyed = AtomicBoolean(false)
    private var handle = 0L
    private var player: ExoPlayer? = null
    private var projection = 2
    private var stereo = 0
    private var returning = false

    private external fun nativeCreate(): Long
    private external fun nativeSetVideo(handle: Long, width: Int, height: Int, aspect: Float)
    private external fun nativeSetLayout(handle: Long, projection: Int, stereo: Int)
    private external fun nativeDestroy(handle: Long)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        val source = intent.getStringExtra(EXTRA_SOURCE)
        if (source.isNullOrEmpty()) {
            Log.e(TAG, "no video source")
            returnToPanel()
            return
        }
        val uri = when (intent.getStringExtra(EXTRA_SOURCE_TYPE)) {
            // PC Link: the PC serves the file over HTTP with Range support.
            "content", "url" -> Uri.parse(source)
            else -> Uri.fromFile(File(source))
        }
        projection = intent.getIntExtra(EXTRA_PROJECTION, 2).coerceIn(0, 2)
        stereo = intent.getIntExtra(EXTRA_STEREO, 0).coerceIn(0, 2)
        val startMs = intent.getLongExtra(EXTRA_POSITION_MS, 0L).coerceAtLeast(0L)

        handle = nativeCreate()
        nativeSetLayout(handle, projection, stereo)

        player = ExoPlayer.Builder(this).build().also { exo ->
            exo.addListener(object : Player.Listener {
                override fun onVideoSizeChanged(videoSize: VideoSize) {
                    if (videoSize.width <= 0 || videoSize.height <= 0 || handle == 0L) return
                    val aspect = videoSize.width * videoSize.pixelWidthHeightRatio / videoSize.height
                    nativeSetVideo(handle, videoSize.width, videoSize.height, aspect)
                }

                override fun onPlayerError(error: PlaybackException) {
                    Log.e(TAG, "playback failed", error)
                    returnToPanel()
                }
            })
            exo.setMediaItem(MediaItem.fromUri(uri), startMs)
            exo.playWhenReady = true
            exo.prepare()
        }

        if (Build.VERSION.SDK_INT >= 33) {
            onBackInvokedDispatcher.registerOnBackInvokedCallback(
                OnBackInvokedDispatcher.PRIORITY_DEFAULT,
            ) { returnToPanel() }
        }
    }

    @Deprecated("Pre-API 33 back handling; API 33+ uses OnBackInvokedDispatcher")
    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        returnToPanel()
    }

    override fun onPause() {
        super.onPause()
        player?.pause()
    }

    override fun onDestroy() {
        destroyed.set(true)
        // Release first: the native loop may then end the session without
        // waiting for this (blocked) UI thread to detach the surface.
        player?.release()
        player = null
        if (handle != 0L) {
            nativeDestroy(handle)
            handle = 0L
        }
        super.onDestroy()
    }

    // ------------------------------------------------ native callbacks ---
    // Called on the OpenXR thread.

    @Suppress("unused")
    private fun onXrVideoSurface(surface: Surface) {
        main.post {
            if (!destroyed.get()) player?.setVideoSurface(surface)
        }
    }

    /** The runtime is stopping the session: nothing may draw into the surface after this. */
    @Suppress("unused")
    private fun onXrSessionStopping() {
        if (destroyed.get()) return
        val done = CountDownLatch(1)
        main.post {
            player?.clearVideoSurface()
            done.countDown()
        }
        done.await(1, TimeUnit.SECONDS)
    }

    @Suppress("unused")
    private fun onXrInput(event: Int) {
        main.post { if (!destroyed.get()) handleInput(event) }
    }

    @Suppress("unused")
    private fun onXrSessionEnded() {
        main.post { if (!destroyed.get()) returnToPanel() }
    }

    private fun handleInput(event: Int) {
        val exo = player ?: return
        when (event) {
            INPUT_TOGGLE_PLAY -> if (exo.isPlaying) exo.pause() else exo.play()
            INPUT_EXIT -> returnToPanel()
            INPUT_SEEK_FORWARD -> exo.seekTo(
                (exo.currentPosition + SEEK_STEP_MS).coerceAtMost(
                    exo.duration.takeIf { it > 0 } ?: Long.MAX_VALUE,
                ),
            )
            INPUT_SEEK_BACK -> exo.seekTo((exo.currentPosition - SEEK_STEP_MS).coerceAtLeast(0L))
            INPUT_CYCLE_STEREO -> {
                stereo = (stereo + 1) % 3
                if (handle != 0L) nativeSetLayout(handle, projection, stereo)
            }
        }
    }

    /** Leaves immersive mode and reopens the file manager panel in Home. */
    private fun returnToPanel() {
        if (returning) return
        returning = true
        val panel = Intent(applicationContext, MainActivity::class.java).apply {
            action = Intent.ACTION_MAIN
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        try {
            val pending = PendingIntent.getActivity(
                applicationContext,
                0,
                panel,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val home = Intent(Intent.ACTION_MAIN).apply {
                addCategory(Intent.CATEGORY_HOME)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                putExtra("extra_launch_in_home_pending_intent", pending)
            }
            startActivity(home)
        } catch (e: Exception) {
            Log.e(TAG, "could not return through Home, opening the panel directly", e)
            try {
                startActivity(panel)
            } catch (_: Exception) {
            }
        }
        finish()
    }
}
