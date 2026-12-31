package com.example.rescue_vision

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import java.nio.FloatBuffer
import kotlin.math.min
import kotlin.math.roundToInt

internal enum class YoloModelConfig(
    val id: String,
    val displayName: String,
    val asset: String,
    val inputSize: Int,
    val confidencePercent: Int,
    val nmsIou: Double,
    val building: Boolean = false,
) {
    COCO("yolov8n", "YOLOv8n (COCO)", "yolov8n.onnx", 640, 35, 0.70),
    BUILDING_3("building", "YOLOv8n (Damaged building 3-epoch pilot)",
        "yolov8n-building-pilot.onnx", 320, 60, 0.50, building = true),
    BUILDING_12("building-12", "YOLOv8n (Damaged building 12-epoch pilot)",
        "yolov8n-building-12-epoch.onnx", 320, 28, 0.50, building = true);

    companion object {
        const val COCO_LABELS = "yolov8n-labels.txt"
    }
}

internal class YoloPhotoDetector(
    context: Context,
    config: YoloModelConfig,
) : AutoCloseable {
    private val inputSize = config.inputSize
    private val confidence = config.confidencePercent / 100f
    private val nmsIou = config.nmsIou.toFloat()
    private val environment = OrtEnvironment.getEnvironment()
    private val labels = if (config.building) listOf("visibly_damaged_building")
        else context.assets.open(YoloModelConfig.COCO_LABELS).bufferedReader().use { it.readLines() }
    private val session = OrtSession.SessionOptions().use { options ->
        options.setIntraOpNumThreads(2)
        val model = context.assets.open(config.asset).use { it.readBytes() }
        environment.createSession(model, options)
    }
    private val pixels = IntArray(inputSize * inputSize)
    private val input = FloatArray(3 * pixels.size)

    fun detect(source: Bitmap, maxResults: Int): List<PhotoDetection> {
        val scale = min(inputSize.toFloat() / source.width, inputSize.toFloat() / source.height)
        val width = (source.width * scale).roundToInt().coerceIn(1, inputSize)
        val height = (source.height * scale).roundToInt().coerceIn(1, inputSize)
        val left = (inputSize - width) / 2
        val top = (inputSize - height) / 2
        val padded = Bitmap.createBitmap(inputSize, inputSize, Bitmap.Config.ARGB_8888)
        try {
            val canvas = Canvas(padded)
            canvas.drawColor(0xff727272.toInt())
            canvas.drawBitmap(source, null, Rect(left, top, left + width, top + height), Paint(Paint.FILTER_BITMAP_FLAG))
            padded.getPixels(pixels, 0, inputSize, 0, 0, inputSize, inputSize)
        } finally {
            padded.recycle()
        }
        for (i in pixels.indices) {
            val rgb = pixels[i]
            input[i] = (rgb shr 16 and 255) / 255f
            input[i + pixels.size] = (rgb shr 8 and 255) / 255f
            input[i + pixels.size * 2] = (rgb and 255) / 255f
        }
        val candidates = OnnxTensor.createTensor(
            environment, FloatBuffer.wrap(input), longArrayOf(1, 3, inputSize.toLong(), inputSize.toLong())
        ).use { tensor ->
            session.run(mapOf("images" to tensor)).use { output ->
                @Suppress("UNCHECKED_CAST")
                val values = (output[0].value as Array<Array<FloatArray>>).single()
                check(values.size == labels.size + 4) { "Unexpected YOLOv8n output shape" }
                buildList {
                    for (i in values[0].indices) {
                        var bestClass = 0
                        for (index in 1 until labels.size) {
                            if (values[index + 4][i] > values[bestClass + 4][i]) bestClass = index
                        }
                        val score = values[bestClass + 4][i]
                        if (score < confidence || !score.isFinite()) continue
                        val x = values[0][i]
                        val y = values[1][i]
                        val halfWidth = values[2][i] / 2
                        val halfHeight = values[3][i] / 2
                        val box = RectF(x - halfWidth, y - halfHeight, x + halfWidth, y + halfHeight)
                        if (!box.isEmpty) add(PhotoDetection(labels[bestClass], score, box))
                    }
                }
            }
        }
        val kept = mutableListOf<PhotoDetection>()
        for (candidate in candidates.sortedByDescending { it.score }) {
            if (kept.any { it.label == candidate.label && overlap(it.box, candidate.box) > nmsIou }) continue
            kept.add(candidate)
            if (kept.size == maxResults) break
        }
        val sx = source.width.toFloat() / width
        val sy = source.height.toFloat() / height
        return kept.mapNotNull { detection ->
            val box = detection.box
            val imageBox = RectF(
                ((box.left - left) * sx).coerceIn(0f, source.width.toFloat()),
                ((box.top - top) * sy).coerceIn(0f, source.height.toFloat()),
                ((box.right - left) * sx).coerceIn(0f, source.width.toFloat()),
                ((box.bottom - top) * sy).coerceIn(0f, source.height.toFloat()),
            )
            detection.copy(box = imageBox).takeUnless { imageBox.isEmpty }
        }
    }

    override fun close() = session.close()

    private fun overlap(a: RectF, b: RectF): Float {
        val intersection = (minOf(a.right, b.right) - maxOf(a.left, b.left)).coerceAtLeast(0f) *
            (minOf(a.bottom, b.bottom) - maxOf(a.top, b.top)).coerceAtLeast(0f)
        return intersection / (a.width() * a.height() + b.width() * b.height() - intersection)
    }
}
