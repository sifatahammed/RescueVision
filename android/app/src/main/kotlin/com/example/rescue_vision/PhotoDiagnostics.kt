package com.example.rescue_vision

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.os.Build
import com.google.mediapipe.framework.image.BitmapImageBuilder
import java.nio.ByteBuffer
import java.security.MessageDigest

private enum class Effect { ORIGINAL, LOW_LIGHT, BLUR, HAZE }

private data class Condition(
    val name: String,
    val effect: Effect,
    val amount: Float,
    val settings: String,
)

private val diagnosticConditions = listOf(
    Condition("Original", Effect.ORIGINAL, 0f, "Unchanged"),
    Condition("Low light · mild", Effect.LOW_LIGHT, 0.70f, "RGB multiplier 0.70"),
    Condition("Low light · strong", Effect.LOW_LIGHT, 0.45f, "RGB multiplier 0.45"),
    Condition("Blur · mild", Effect.BLUR, 2f, "Downsample by 2, then upscale"),
    Condition("Blur · strong", Effect.BLUR, 4f, "Downsample by 4, then upscale"),
    Condition("Haze · mild", Effect.HAZE, 51f, "RGB 220/225/230 overlay, alpha 51/255"),
    Condition("Haze · strong", Effect.HAZE, 102f, "RGB 220/225/230 overlay, alpha 102/255"),
)

internal fun detectorModelName(useYolo: Boolean): String =
    if (useYolo) YoloModelConfig.COCO.displayName else "EfficientDet-Lite0"

internal data class PhotoDetection(val label: String, val score: Float, val box: RectF)

internal class PhotoDetector(
    context: Context,
    useYolo: Boolean,
    val maxResults: Int = 10,
    buildingModel: YoloModelConfig? = null,
) : AutoCloseable {
    val config = buildingModel ?: YoloModelConfig.COCO.takeIf { useYolo }
    val model = config?.displayName ?: detectorModelName(false)
    val modelId = config?.id ?: "efficientdet"
    val modelSha256: String by lazy {
        val digest = MessageDigest.getInstance("SHA-256")
        context.assets.open(config?.asset ?: BASELINE_MODEL_ASSET).use { stream ->
            val buffer = ByteArray(8192)
            var size = stream.read(buffer)
            while (size != -1) {
                digest.update(buffer, 0, size)
                size = stream.read(buffer)
            }
        }
        digest.digest().joinToString("") { "%02x".format(it.toInt() and 0xff) }
    }
    private val yolo = config?.let { YoloPhotoDetector(context, it) }
    private val baseline = if (config == null) createBaselineDetector(context, maxResults) else null

    fun detect(source: Bitmap): List<PhotoDetection> =
        withInput(source) { detect -> detect() }

    fun <T> withInput(source: Bitmap, run: (() -> List<PhotoDetection>) -> T): T {
        yolo?.let { detector -> return run { detector.detect(source, maxResults) } }

        // Closing a MediaPipe image recycles its bitmap. Keep the caller's bitmap usable.
        val ownedBitmap = checkNotNull(source.copy(Bitmap.Config.ARGB_8888, false))
        val image = try {
            BitmapImageBuilder(ownedBitmap).build()
        } catch (error: Exception) {
            ownedBitmap.recycle()
            throw error
        }
        val detector = checkNotNull(baseline)
        return image.use {
            run {
                detector.detect(image).detections().mapNotNull { detection ->
                    val category = detection.categories().firstOrNull() ?: return@mapNotNull null
                    PhotoDetection(
                        category.categoryName().ifBlank { "Object" },
                        category.score(),
                        detection.boundingBox(),
                    )
                }
            }
        }
    }

    override fun close() {
        baseline?.close()
        yolo?.close()
    }
}

internal fun runPhotoDiagnostics(source: Bitmap, detector: PhotoDetector): Map<String, Any> {
    val thresholds = detector.config?.takeIf { it.building }?.let { listOf(it.confidencePercent) }
        ?: listOf(35, 50, 65, 80, 95)
    val rows = diagnosticConditions.map { condition ->
        val frame = renderCondition(source, condition)
        val start = System.nanoTime()
        val (detections, detectorMs) = try {
            val results = detector.detect(frame)
            results to ((System.nanoTime() - start) / 1_000_000.0)
        } finally {
            frame.recycle()
        }
        val predictions = detections.mapNotNull { detection ->
            val box = detection.box
            val left = (box.left.toDouble() / source.width).coerceIn(0.0, 1.0)
            val top = (box.top.toDouble() / source.height).coerceIn(0.0, 1.0)
            val right = (box.right.toDouble() / source.width).coerceIn(0.0, 1.0)
            val bottom = (box.bottom.toDouble() / source.height).coerceIn(0.0, 1.0)
            if (left >= right || top >= bottom) return@mapNotNull null
            mapOf("label" to detection.label, "score" to detection.score.toDouble(),
                "left" to left, "top" to top, "right" to right, "bottom" to bottom)
        }
        val metrics = thresholds.map { threshold ->
            val passing = detections.filter { it.score + 0.0000001f >= threshold / 100f }
            mapOf(
                "count" to passing.size,
                "meanScore" to if (passing.isEmpty()) null else passing.map { it.score }.average(),
                "labels" to passing.groupingBy { it.label }.eachCount().toSortedMap(),
            )
        }
        mapOf(
            "condition" to condition.name,
            "settings" to condition.settings,
            "detectorMs" to detectorMs,
            "metrics" to metrics,
            "predictions" to predictions,
        )
    }
    return mapOf(
        "width" to source.width,
        "height" to source.height,
        "pixelSha256" to pixelFingerprint(source),
        "device" to Build.MODEL,
        "android" to Build.VERSION.RELEASE,
        "model" to detector.model,
        "modelId" to detector.modelId,
        "modelSha256" to detector.modelSha256,
        "maxDetectorResults" to detector.maxResults,
        "minimumDetectorConfidence" to ((detector.config?.confidencePercent ?: 35) / 100.0),
        "thresholds" to thresholds,
        "rows" to rows,
    ) + (detector.config?.let { mapOf("nmsIou" to it.nmsIou) } ?: emptyMap())
}

private fun renderCondition(source: Bitmap, condition: Condition): Bitmap {
    val frame = Bitmap.createBitmap(source.width, source.height, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(frame)
    val bounds = Rect(0, 0, source.width, source.height)
    val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    when (condition.effect) {
        Effect.LOW_LIGHT -> {
            val amount = condition.amount
            paint.colorFilter = ColorMatrixColorFilter(
                ColorMatrix().apply { setScale(amount, amount, amount, 1f) },
            )
            canvas.drawBitmap(source, null, bounds, paint)
        }
        Effect.BLUR -> {
            val factor = condition.amount.toInt()
            val reduced = Bitmap.createScaledBitmap(
                source, (source.width / factor).coerceAtLeast(1),
                (source.height / factor).coerceAtLeast(1), true,
            )
            canvas.drawBitmap(reduced, null, bounds, paint)
            if (reduced !== source) reduced.recycle()
        }
        Effect.HAZE -> {
            canvas.drawBitmap(source, null, bounds, paint)
            canvas.drawColor(Color.argb(condition.amount.toInt(), 220, 225, 230))
        }
        Effect.ORIGINAL -> canvas.drawBitmap(source, null, bounds, paint)
    }
    return frame
}

private fun pixelFingerprint(bitmap: Bitmap): String {
    val digest = MessageDigest.getInstance("SHA-256")
    digest.update(ByteBuffer.allocate(8).putInt(bitmap.width).putInt(bitmap.height).array())
    val pixels = IntArray(bitmap.width)
    val row = ByteBuffer.allocate(bitmap.width * 4)
    for (y in 0 until bitmap.height) {
        bitmap.getPixels(pixels, 0, bitmap.width, 0, y, bitmap.width, 1)
        row.clear()
        pixels.forEach { row.putInt(it) }
        digest.update(row.array())
    }
    return digest.digest().joinToString("") { "%02x".format(it.toInt() and 0xff) }
}
