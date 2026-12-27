package com.cbv.filehub

import android.app.DownloadManager
import android.content.Context
import android.net.Uri

/** ML Kit exposes completion, but not byte counts. Observe our own active
 * Google Translate transfers only. A missing row never means success. */
internal object TranslationPackProgress {
    fun read(context: Context, languages: List<String>): Map<String, Double> {
        val manager = context.getSystemService(DownloadManager::class.java) ?: return emptyMap()
        val query = DownloadManager.Query().setFilterByStatus(
            DownloadManager.STATUS_RUNNING or DownloadManager.STATUS_PAUSED or DownloadManager.STATUS_PENDING
        )
        val result = mutableMapOf<String, Double>()
        manager.query(query)?.use { rows ->
            val uri = rows.getColumnIndexOrThrow(DownloadManager.COLUMN_URI)
            val received = rows.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)
            val total = rows.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)
            while (rows.moveToNext()) {
                val url = Uri.parse(rows.getString(uri) ?: continue)
                if (url.host != "dl.google.com" && url.host != "redirector.gvt1.com") continue
                val path = url.path?.substringAfter("/translate/offline/", "") ?: continue
                if (path.isEmpty()) continue
                // ML Kit 17 uses language pairs such as en_vi. Never assign
                // unrelated transfers to a pack based on their start time.
                val tokens = path.split('/', '_', '-', '.')
                val code = languages.singleOrNull { it in tokens } ?: continue
                val size = rows.getLong(total)
                if (size <= 0) continue
                result[code] = (rows.getLong(received).toDouble() / size).coerceIn(0.0, 1.0)
            }
        }
        return result
    }
}
