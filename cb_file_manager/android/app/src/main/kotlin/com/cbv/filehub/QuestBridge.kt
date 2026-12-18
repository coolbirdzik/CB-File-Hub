package com.cbv.filehub

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Meta Quest (Horizon OS) integration for the Flutter panel:
 * `cb_file_manager/quest`. Lives in the main source set so every build can
 * answer `getInfo`; the immersive player itself
 * (`com.cbv.filehub.vr.VrVideoActivity`) exists only in Quest builds
 * (dart-define CB_QUEST=true). See docs/features/13-meta-quest.md.
 */
class QuestBridge(private val activity: Activity) {
    companion object {
        const val CHANNEL = "cb_file_manager/quest"
        private const val TAG = "QuestBridge"
        private const val VR_ACTIVITY = "com.cbv.filehub.vr.VrVideoActivity"

        // The features Meta's metavrx.os.HorizonOsDetector checks.
        private val HORIZON_OS_FEATURES = listOf(
            "oculus.hardware.standalone_vr",
            "horizonos.software.horizon_os",
        )
    }

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInfo" -> result.success(
                    mapOf(
                        "isHorizonOs" to isHorizonOs(),
                        "vrPlayerAvailable" to vrPlayerAvailable(),
                    ),
                )
                "launchVrVideo" -> {
                    val source = call.argument<String>("source")
                    if (source.isNullOrEmpty() || !vrPlayerAvailable()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val sourceType = call.argument<String>("sourceType") ?: "file"
                    val intent = Intent(Intent.ACTION_MAIN).apply {
                        component = ComponentName(activity, VR_ACTIVITY)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        if (sourceType == "content") {
                            // The panel's own grant ends with its task.
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        putExtra("source", source)
                        putExtra("sourceType", sourceType)
                        putExtra("projection", call.argument<Int>("projection") ?: 2)
                        putExtra("stereo", call.argument<Int>("stereo") ?: 0)
                        putExtra(
                            "positionMs",
                            (call.argument<Number>("positionMs") ?: 0).toLong(),
                        )
                    }
                    try {
                        activity.startActivity(intent)
                    } catch (e: Exception) {
                        Log.e(TAG, "could not start the VR player", e)
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    result.success(true)
                    // Exclusive hybrid switch (Meta hybrid-app guide): the
                    // panel must not keep running behind immersive mode. The
                    // tab workspace is restored when the player returns.
                    activity.window.decorView.post { activity.finishAndRemoveTask() }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun isHorizonOs(): Boolean {
        val pm = activity.packageManager
        return HORIZON_OS_FEATURES.any { pm.hasSystemFeature(it) }
    }

    private fun vrPlayerAvailable(): Boolean = try {
        activity.packageManager.getActivityInfo(ComponentName(activity, VR_ACTIVITY), 0)
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }
}
