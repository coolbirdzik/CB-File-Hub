package com.cbv.filehub

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.SystemClock
import java.nio.ByteBuffer
import java.nio.ByteOrder

/** Decode a bounded window independently of the playback decoder. Use timestamps,
 * including decoder preroll and audio-track offsets, rather than byte counts. */
internal object SubtitleAudio {
    fun read(context: Context?, source: String, track: Int, startMs: Int,
             durationMs: Int, cancelled: () -> Boolean): FloatArray {
        require(startMs >= 0 && durationMs in 1..30000 && track >= 0)
        val extractor = MediaExtractor()
        try {
            when {
                source.startsWith("/") -> extractor.setDataSource(source)
                source.startsWith("content://") ->
                    extractor.setDataSource(requireNotNull(context), Uri.parse(source), null)
                else -> error("Expected a local video")
            }
            val index = (0 until extractor.trackCount).filter {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true
            }.getOrNull(track) ?: error("Audio track unavailable")
            extractor.selectTrack(index)
            val start = startMs * 1000L
            val end = start + durationMs * 1000L
            extractor.seekTo(start, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            val format = extractor.getTrackFormat(index)
            val codec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            val samples = FloatArray(durationMs * 16)
            val counts = IntArray(samples.size)
            try {
                codec.configure(format, null, null, 0)
                codec.start()
                val info = MediaCodec.BufferInfo()
                var eof = false
                val deadline = SystemClock.elapsedRealtime() + 30000
                while (!cancelled()) {
                    check(SystemClock.elapsedRealtime() < deadline) { "Audio decoder timed out" }
                    if (!eof) {
                        val input = codec.dequeueInputBuffer(5000)
                        if (input >= 0) {
                            val time = extractor.sampleTime
                            val size = if (time < 0 || time >= end) -1
                                else extractor.readSampleData(codec.getInputBuffer(input)!!, 0)
                            eof = size < 0
                            codec.queueInputBuffer(input, 0, size.coerceAtLeast(0), time.coerceAtLeast(0),
                                if (eof) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                            if (!eof) extractor.advance()
                        }
                    }
                    val output = codec.dequeueOutputBuffer(info, 5000)
                    if (output < 0) continue
                    try {
                        if (info.size > 0) {
                            val block = codec.getOutputBuffer(output)!!.order(ByteOrder.nativeOrder())
                            block.position(info.offset)
                            block.limit(info.offset + info.size)
                            mix(block, codec.getOutputFormat(output), info.presentationTimeUs - start,
                                samples, counts)
                        }
                    } finally {
                        codec.releaseOutputBuffer(output, false)
                    }
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0 ||
                        info.presentationTimeUs >= end) break
                }
            } finally {
                codec.release()
            }
            check(!cancelled()) { "Cancelled" }
            for (i in samples.indices) {
                if (counts[i] > 0) samples[i] /= counts[i].toFloat()
            }
            return samples
        } finally {
            extractor.release()
        }
    }

    private fun mix(block: ByteBuffer, format: MediaFormat, offsetUs: Long,
                    samples: FloatArray, counts: IntArray) {
        val channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        val rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        val encoding = if (format.containsKey(MediaFormat.KEY_PCM_ENCODING))
            format.getInteger(MediaFormat.KEY_PCM_ENCODING) else AudioFormat.ENCODING_PCM_16BIT
        val bytes = when (encoding) {
            AudioFormat.ENCODING_PCM_16BIT -> 2
            AudioFormat.ENCODING_PCM_FLOAT -> 4
            else -> error("Unsupported PCM encoding $encoding")
        }
        require(channels > 0 && rate > 0)
        val frames = block.remaining() / (bytes * channels)
        for (frame in 0 until frames) {
            var mono = 0f
            repeat(channels) { mono += if (bytes == 2) block.short / 32768f else block.float }
            val position = offsetUs * 0.016 + frame * 16000.0 / rate
            if (position < 0 || position >= samples.size) continue
            val first = position.toInt()
            val last = if (rate >= 16000) first else
                (position + 16000.0 / rate).toInt() - 1
            for (i in first..minOf(last, samples.lastIndex)) {
                samples[i] += mono
                counts[i] += channels
            }
        }
    }
}
