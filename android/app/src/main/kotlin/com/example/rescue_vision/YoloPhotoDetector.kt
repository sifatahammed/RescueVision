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

internal class YoloPhotoDetector(
    context: Context,
    building: Boolean = false,
) : AutoCloseable {
    private val inputSize = if (building) 320 else 640
    private val confidence = if (building) BUILDING_CONFIDENCE else 0.35f
    private val nmsIou = if (building) BUILDING_NMS_IOU else 0.70f
    private val environment = OrtEnvironment.getEnvironment()
    private val labels = if (building) listOf("visibly_damaged_building")
        else context.assets.open("yolov8n-labels.txt").bufferedReader().use { it.readLines() }
    private val session = OrtSession.SessionOptions().use { options ->
        options.setIntraOpNumThreads(2)
        val model = context.assets.open(if (building) BUILDING_ASSET else "yolov8n.onnx").use { it.readBytes() }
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

    companion object {
        const val BUILDING_ASSET = "yolov8n-building-pilot.onnx"
        const val BUILDING_CONFIDENCE = 0.60f
        const val BUILDING_NMS_IOU = 0.50f
    }
}
