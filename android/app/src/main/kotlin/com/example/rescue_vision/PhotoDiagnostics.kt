package com.example.rescue_vision

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Paint
import android.graphics.Rect
import com.google.mediapipe.framework.image.BitmapImageBuilder

internal fun runPhotoDiagnostics(context: Context, source: Bitmap): Map<String, Any> {
    val thresholds = listOf(35, 50, 65, 80, 95)
    val conditions = listOf("Original", "Low light", "Blur", "Haze")
    val rows = createBaselineDetector(context).use { detector ->
        conditions.map { condition ->
            val frame = Bitmap.createBitmap(source.width, source.height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(frame)
            val paint = Paint(Paint.FILTER_BITMAP_FLAG)
            when (condition) {
                "Low light" -> {
                    paint.colorFilter = ColorMatrixColorFilter(
                        ColorMatrix().apply { setScale(0.45f, 0.45f, 0.45f, 1f) },
                    )
                    canvas.drawBitmap(source, 0f, 0f, paint)
                }
                "Blur" -> {
                    val reduced = Bitmap.createScaledBitmap(
                        source, (source.width / 4).coerceAtLeast(1),
                        (source.height / 4).coerceAtLeast(1), true,
                    )
                    canvas.drawBitmap(reduced, null, Rect(0, 0, source.width, source.height), paint)
                    if (reduced !== source) reduced.recycle()
                }
                "Haze" -> {
                    canvas.drawBitmap(source, 0f, 0f, paint)
                    canvas.drawColor(Color.argb(102, 220, 225, 230))
                }
                else -> canvas.drawBitmap(source, 0f, 0f, paint)
            }
            val image = BitmapImageBuilder(frame).build()
            val scores = try {
                detector.detect(image).detections().mapNotNull { it.categories().firstOrNull()?.score() }
            } finally {
                image.close()
            }
            mapOf(
                "condition" to condition,
                "counts" to thresholds.map { threshold ->
                    scores.count { it + 0.0000001f >= threshold / 100f }
                },
            )
        }
    }
    return mapOf(
        "width" to source.width, "height" to source.height,
        "thresholds" to thresholds, "rows" to rows,
    )
}
