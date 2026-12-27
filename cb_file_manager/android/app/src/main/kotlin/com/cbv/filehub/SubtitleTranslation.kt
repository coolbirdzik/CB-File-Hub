package com.cbv.filehub

import com.google.android.gms.tasks.Task
import com.google.mlkit.common.model.DownloadConditions
import com.google.mlkit.common.model.RemoteModelManager
import com.google.mlkit.nl.translate.TranslateLanguage
import com.google.mlkit.nl.translate.TranslateRemoteModel
import com.google.mlkit.nl.translate.Translation
import com.google.mlkit.nl.translate.Translator
import com.google.mlkit.nl.translate.TranslatorOptions
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel.Result

/** Each Whisper session holds at most one translator. All tasks complete on
 * the main thread. Only the explicit download action can fetch a model. */
internal class SubtitleTranslation {
    private var pair: Pair<String, String>? = null
    private var client: Translator? = null

    fun close() {
        client?.close()
        client = null
        pair = null
    }

    fun translate(call: MethodCall, result: Result) {
        val source = call.argument<String>("from")!!
        val target = call.argument<String>("to")!!
        if (pair != (source to target)) {
            close()
            client = Translation.getClient(
                TranslatorOptions.Builder()
                    .setSourceLanguage(source)
                    .setTargetLanguage(target)
                    .build()
            )
            pair = source to target
        }
        client!!.translate(call.argument<String>("text")!!).reply(result) { it }
    }

    companion object {
        private fun <T> Task<T>.reply(result: Result, value: (T) -> Any?) {
            addOnCompleteListener { task ->
                if (task.isSuccessful) result.success(value(task.result))
                else result.error("translation", task.exception?.message ?: "Cancelled", null)
            }
        }

        fun manage(call: MethodCall, result: Result): Boolean {
            when (call.method) {
                "languagePacks" -> RemoteModelManager.getInstance()
                    .getDownloadedModels(TranslateRemoteModel::class.java)
                    .reply(result) { models ->
                        mapOf(
                            "available" to TranslateLanguage.getAllLanguages().toList(),
                            "installed" to models.map { it.language }
                        )
                    }
                "downloadPack", "deletePack" -> {
                    val language = call.argument<String>("language")!!
                    val model = TranslateRemoteModel.Builder(language).build()
                    val manager = RemoteModelManager.getInstance()
                    val task = if (call.method == "downloadPack") {
                        manager.download(model, DownloadConditions.Builder().build())
                    } else {
                        manager.deleteDownloadedModel(model)
                    }
                    task.addOnCompleteListener {
                        if (it.isSuccessful) result.success(null)
                        else result.error("translation", it.exception?.message ?: "Cancelled", null)
                    }
                }
                else -> return false
            }
            return true
        }
    }
}
