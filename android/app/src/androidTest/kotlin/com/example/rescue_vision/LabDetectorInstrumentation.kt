package com.example.rescue_vision

import android.app.Activity
import android.app.Instrumentation
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Bundle
import java.security.MessageDigest

class LabDetectorInstrumentation : Instrumentation() {
    override fun onCreate(arguments: Bundle?) {
        super.onCreate(arguments)
        start()
    }

    override fun onStart() {
        val result = Bundle()
        try {
            val source = context.assets.open("lab-building-fixture.jpg").use {
                val options = BitmapFactory.Options().apply {
                    inPreferredConfig = Bitmap.Config.ARGB_8888
                }
                checkNotNull(BitmapFactory.decodeStream(it, null, options))
            }
            try {
                checkDiagnostics(source, YoloModelConfig.BUILDING_3, "building", 60)
                checkDiagnostics(source, YoloModelConfig.BUILDING_12, "building-12", 28)
            } finally {
                source.recycle()
            }
            result.putString("stream", "\nPASS: both Lab building models\n")
            finish(Activity.RESULT_OK, result)
        } catch (error: Throwable) {
            result.putString("stream", "\nFAIL: ${error.stackTraceToString()}\n")
            finish(Activity.RESULT_FIRST_USER, result)
        }
    }

    private fun checkDiagnostics(
        source: Bitmap,
        config: YoloModelConfig,
        expectedId: String,
        confidencePercent: Int,
    ) {
        val context = targetContext
        val expectedHash = context.assets.open(config.asset).use { stream ->
            MessageDigest.getInstance("SHA-256").digest(stream.readBytes())
                .joinToString("") { "%02x".format(it.toInt() and 0xff) }
        }
        val report = PhotoDetector(context, useYolo = false, maxResults = 30, buildingModel = config)
            .use { runPhotoDiagnostics(source, it) }

        check(report["modelId"] == expectedId) { "Unexpected model ID: ${report["modelId"]}" }
        check(report["modelSha256"] == expectedHash) { "Model fingerprint mismatch for $expectedId" }
        check(report["nmsIou"] == 0.50) { "Expected NMS IoU 0.50 for $expectedId" }
        check(report["minimumDetectorConfidence"] == confidencePercent / 100.0)
        check(report["thresholds"] == listOf(confidencePercent))

        val rows = (report["rows"] as List<*>).map { it as Map<*, *> }
        check(rows.size == 7) { "Expected seven conditions for $expectedId" }
        val original = rows.single { it["condition"] == "Original" }
        check((original["predictions"] as List<*>).isNotEmpty()) {
            "Expected at least one original-photo detection from $expectedId"
        }
        for (row in rows) {
            val predictions = row["predictions"] as List<*>
            check(predictions.size <= 30)
            for (item in predictions) {
                val box = item as Map<*, *>
                check(box["label"] == "visibly_damaged_building")
                val score = (box["score"] as Number).toDouble()
                check(score >= (confidencePercent / 100f).toDouble() && score <= 1.0)
                val left = (box["left"] as Number).toDouble()
                val top = (box["top"] as Number).toDouble()
                val right = (box["right"] as Number).toDouble()
                val bottom = (box["bottom"] as Number).toDouble()
                check(left in 0.0..1.0 && top in 0.0..1.0 &&
                    right in 0.0..1.0 && bottom in 0.0..1.0 && left < right && top < bottom) {
                    "Invalid normalized box from $expectedId in ${row["condition"]}: $box"
                }
            }
        }
    }
}
