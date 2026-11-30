package cn.com.loshop.zhongyu_toolbox

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/**
 * Android side of the video board pipeline.
 *
 * Frames come from MediaMetadataRetriever and the audio track is remuxed (not
 * re-encoded) through MediaExtractor + MediaMuxer, so the phone needs no
 * external ffmpeg build.
 */
class VideoBoardBridge(private val channel: MethodChannel) {
    companion object {
        private const val WIDTH = 1920
        private const val HEIGHT = 1080
        private const val TIMEOUT_US = 10_000L
    }

    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "available" -> result.success(true)
            "probe" -> runNative(result) { probe(call) }
            "extractFrames" -> runNative(result) { extractFrames(call) }
            "extractAudio" -> runNative(result) { extractAudio(call) }
            else -> result.notImplemented()
        }
    }

    private fun runNative(result: MethodChannel.Result, block: () -> Any?) {
        executor.execute {
            try {
                val value = block()
                main.post { result.success(value) }
            } catch (error: Throwable) {
                main.post { result.error("video", error.message ?: "本机解码失败", null) }
            }
        }
    }

    private fun probe(call: MethodCall): Map<String, Any> {
        val path = requirePath(call)
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(path)
            val duration = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_DURATION,
            )?.toLongOrNull() ?: 0L
            if (duration <= 0L) throw IllegalArgumentException("无法确认视频时长")
            val width = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH,
            )?.toIntOrNull() ?: 0
            val height = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT,
            )?.toIntOrNull() ?: 0
            val rotation = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION,
            )?.toIntOrNull() ?: 0
            val hasAudio = retriever.extractMetadata(
                MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO,
            ) == "yes"
            return mapOf(
                "durationMs" to duration.toInt(),
                "width" to width,
                "height" to height,
                "codec" to (retriever.extractMetadata(
                    MediaMetadataRetriever.METADATA_KEY_VIDEO_CODEC,
                ) ?: ""),
                "hasAudio" to hasAudio,
                "rotated" to (rotation % 360 != 0),
                "colorTransfer" to "",
            )
        } finally {
            retriever.release()
        }
    }

    private fun extractFrames(call: MethodCall): Int {
        val path = requirePath(call)
        val directory = call.argument<String>("outputDirectory")
            ?: throw IllegalArgumentException("缺少输出目录")
        val startMs = (call.argument<Number>("startMs") ?: 0).toLong()
        val durationMs = (call.argument<Number>("durationMs") ?: 0).toLong()
        val fps = (call.argument<Number>("fps") ?: 15).toInt()
        val exposure = call.argument<Boolean>("exposure") == true
        if (durationMs <= 0L) throw IllegalArgumentException("片段时长无效")
        val total = ceil(durationMs * fps / 1000.0).toInt().coerceAtLeast(1)
        val output = File(directory)
        output.mkdirs()
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(path)
            for (index in 0 until total) {
                val timeMs = startMs + index * 1000L / fps
                val bitmap = if (exposure) {
                    blendedFrame(retriever, timeMs, fps)
                } else {
                    retriever.getFrameAtTime(timeMs * 1000L, MediaMetadataRetriever.OPTION_CLOSEST)
                } ?: continue
                val composed = letterbox(bitmap)
                bitmap.recycle()
                val file = File(output, String.format("%06d.jpg", index + 1))
                file.outputStream().use { stream ->
                    composed.compress(Bitmap.CompressFormat.JPEG, 85, stream)
                }
                composed.recycle()
                if (index % 2 == 0) {
                    main.post { channel.invokeMethod("progress", index) }
                }
            }
            return output.listFiles { file -> file.extension.equals("jpg", true) }?.size ?: 0
        } finally {
            retriever.release()
        }
    }

    /** Two or three samples averaged around the instant, approximating a 180° shutter. */
    private fun blendedFrame(
        retriever: MediaMetadataRetriever,
        timeMs: Long,
        fps: Int,
    ): Bitmap? {
        val spanMs = 1000.0 / (fps * 2)
        val offsets = if (fps == 15) {
            listOf(-spanMs / 2, spanMs / 2) to listOf(0.5f, 0.5f)
        } else {
            listOf(-spanMs / 2, 0.0, spanMs / 2) to listOf(0.25f, 0.5f, 0.25f)
        }
        val frames = offsets.first.map { offset ->
            retriever.getFrameAtTime(
                ((timeMs + offset) * 1000).toLong().coerceAtLeast(0L),
                MediaMetadataRetriever.OPTION_CLOSEST,
            )
        }
        if (frames.all { it == null }) return null
        val first = frames.firstOrNull { it != null }!!
        val result = Bitmap.createBitmap(first.width, first.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(result)
        val paint = Paint()
        canvas.drawColor(Color.BLACK)
        frames.forEachIndexed { index, frame ->
            if (frame == null) return@forEachIndexed
            paint.alpha = (offsets.second[index] * 255).toInt().coerceIn(0, 255)
            canvas.drawBitmap(frame, 0f, 0f, paint)
            if (frame !== first) frame.recycle()
        }
        first.recycle()
        return result
    }

    /** Scales with aspect preserved and pads to 1920×1080 with black. */
    private fun letterbox(source: Bitmap): Bitmap {
        val target = Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(target)
        canvas.drawColor(Color.BLACK)
        val scale = min(WIDTH.toFloat() / source.width, HEIGHT.toFloat() / source.height)
        val matrix = Matrix().apply {
            postScale(scale, scale)
            postTranslate(
                (WIDTH - source.width * scale) / 2f,
                (HEIGHT - source.height * scale) / 2f,
            )
        }
        canvas.drawBitmap(source, matrix, Paint(Paint.FILTER_BITMAP_FLAG))
        return target
    }

    private fun extractAudio(call: MethodCall): Boolean {
        val path = requirePath(call)
        val outputPath = call.argument<String>("outputPath")
            ?: throw IllegalArgumentException("缺少输出路径")
        val startMs = (call.argument<Number>("startMs") ?: 0).toLong()
        val durationMs = (call.argument<Number>("durationMs") ?: 0).toLong()
        val extractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        try {
            extractor.setDataSource(path)
            var audioTrack = -1
            var format: MediaFormat? = null
            for (index in 0 until extractor.trackCount) {
                val candidate = extractor.getTrackFormat(index)
                val mime = candidate.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    audioTrack = index
                    format = candidate
                    break
                }
            }
            if (audioTrack < 0 || format == null) return false
            extractor.selectTrack(audioTrack)
            extractor.seekTo(startMs * 1000L, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
            val target = File(outputPath)
            target.parentFile?.mkdirs()
            if (target.exists()) target.delete()
            val activeMuxer = MediaMuxer(
                target.absolutePath,
                MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4,
            )
            muxer = activeMuxer
            val track = activeMuxer.addTrack(format)
            activeMuxer.start()
            val endUs = (startMs + durationMs) * 1000L
            val buffer = ByteBuffer.allocateDirect(256 * 1024)
            val info = MediaCodec.BufferInfo()
            while (true) {
                val size = extractor.readSampleData(buffer, 0)
                if (size < 0) break
                val time = extractor.sampleTime
                if (time > endUs) break
                info.offset = 0
                info.size = size
                info.presentationTimeUs = max(0L, time - startMs * 1000L)
                info.flags = extractor.sampleFlags
                activeMuxer.writeSampleData(track, buffer, info)
                extractor.advance()
            }
            activeMuxer.stop()
            return target.exists() && target.length() > 0
        } catch (error: Throwable) {
            return false
        } finally {
            try {
                muxer?.release()
            } catch (_: Throwable) {
            }
            extractor.release()
        }
    }

    private fun requirePath(call: MethodCall): String {
        val path = call.argument<String>("path") ?: throw IllegalArgumentException("缺少视频路径")
        if (!File(path).exists()) throw IllegalArgumentException("视频文件不存在")
        return path
    }
}
