package com.example.rescue_vision

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.util.Log
import androidx.core.content.FileProvider
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.objectdetector.ObjectDetector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileNotFoundException
import java.util.concurrent.Executors
import kotlin.math.max

class MainActivity : FlutterActivity() {
    private val analysis = Executors.newSingleThreadExecutor()
    private var pending: MethodChannel.Result? = null
    private var cameraPhoto: File? = null
    private var pendingExport: Pair<MethodChannel.Result, String>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rescue_vision/detector")
            .setMethodCallHandler { call, result ->
                when {
                    call.method == "exportAssessment" -> exportAssessment(call, result)
                    call.method == "assessmentDirectory" -> result.success(noBackupFilesDir.resolve("assessments").path)
                    call.method !in setOf("pickAndAnalyze", "captureAndAnalyze", "benchmarkPhoto") -> result.notImplemented()
                    pending != null || pendingExport != null -> result.error("busy", "Another action is already in progress.", null)
                    else -> {
                        val useCamera = call.method == "captureAndAnalyze"
                        pending = result
                        try {
                            if (useCamera) {
                                val folder = File(cacheDir, "camera").apply { mkdirs() }
                                val photo = File.createTempFile("capture-", ".jpg", folder)
                                cameraPhoto = photo
                                val uri = FileProvider.getUriForFile(this, "$packageName.camera", photo)
                                startActivityForResult(Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                                    putExtra(MediaStore.EXTRA_OUTPUT, uri)
                                    clipData = ClipData.newRawUri("Capture photo", uri)
                                    addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }, TAKE_PHOTO)
                            } else {
                                startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = "image/*"
                                }, if (call.method == "benchmarkPhoto") BENCHMARK_PHOTO else PICK_PHOTO)
                            }
                        } catch (_: Exception) {
                            cameraPhoto?.delete()
                            cameraPhoto = null
                            pending = null
                            result.error("input", if (useCamera) "Could not open the camera." else "Could not open the photo picker.", null)
                        }
                    }
                }
            }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == EXPORT_ASSESSMENT) {
            finishExport(resultCode, data?.data)
            return
        }
        if (requestCode != PICK_PHOTO && requestCode != TAKE_PHOTO && requestCode != BENCHMARK_PHOTO) return
        val result = pending ?: return
        val uri = data?.data
        val photo = if (requestCode == TAKE_PHOTO) cameraPhoto else null
        if (requestCode == TAKE_PHOTO) cameraPhoto = null
        if (resultCode != Activity.RESULT_OK) {
            photo?.delete()
            pending = null
            result.success(null)
            return
        }
        analysis.execute {
            val outcome = runCatching {
                if (requestCode == TAKE_PHOTO) {
                    val bitmap = if (photo != null && photo.length() > 0) {
                        decodePhoto(FileProvider.getUriForFile(this, "$packageName.camera", photo))
                    } else {
                        (data?.extras?.get("data") as? Bitmap)
                            ?.copy(Bitmap.Config.ARGB_8888, false)
                            ?: throw FileNotFoundException("The camera did not return a photo.")
                    }
                    analyze(bitmap)
                } else if (requestCode == BENCHMARK_PHOTO) {
                    benchmark(uri ?: throw FileNotFoundException("No photo selected."))
                } else {
                    analyze(decodePhoto(uri ?: throw FileNotFoundException("No photo selected.")))
                }
            }
            photo?.delete()
            runOnUiThread {
                if (pending !== result) return@runOnUiThread
                pending = null
                outcome.fold(
                    onSuccess = { result.success(it) },
                    onFailure = { error ->
                        Log.w("RescueVision", "Photo analysis failed", error)
                        val message = if (error is FileNotFoundException)
                            "The offline model or selected photo is unavailable."
                        else if (requestCode == BENCHMARK_PHOTO) "Could not complete the device benchmark."
                        else "Could not analyze this photo on the device."
                        result.error("analysis", message, null)
                    },
                )
            }
        }
    }

    private fun exportAssessment(call: MethodCall, result: MethodChannel.Result) {
        if (pendingExport != null || pending != null) {
            result.error("busy", "Another action is in progress.", null)
            return
        }
        val name = call.argument<String>("name")
        val mime = call.argument<String>("mime")
        val content = call.argument<String>("content")
        if (name == null || mime == null || content == null) {
            result.error("export", "Export information is missing.", null)
            return
        }
        pendingExport = result to content
        try {
            startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = mime
                putExtra(Intent.EXTRA_TITLE, name)
            }, EXPORT_ASSESSMENT)
        } catch (_: Exception) {
            pendingExport = null
            result.error("export", "Could not open the save dialog.", null)
        }
    }

    private fun finishExport(resultCode: Int, uri: Uri?) {
        val request = pendingExport ?: return
        val (result, content) = request
        if (resultCode != Activity.RESULT_OK || uri == null) {
            pendingExport = null
            result.success(false)
            return
        }
        analysis.execute {
            val saved = runCatching {
                val output = contentResolver.openOutputStream(uri, "wt")
                    ?: throw FileNotFoundException("The export destination could not be opened.")
                output.use { it.write(content.toByteArray(Charsets.UTF_8)) }
            }
            runOnUiThread {
                if (pendingExport !== request) return@runOnUiThread
                pendingExport = null
                saved.fold(
                    onSuccess = { result.success(true) },
                    onFailure = { result.error("export", "Could not write the export.", null) },
                )
            }
        }
    }

    private fun benchmark(uri: Uri): Map<String, Any> {
        val bitmap = decodePhoto(uri)
        val width = bitmap.width
        val height = bitmap.height
        val samples = createDetector().use { detector ->
            val image = BitmapImageBuilder(bitmap).build()
            try {
                repeat(10) { detector.detect(image) }
                List(50) {
                    val start = System.nanoTime()
                    detector.detect(image)
                    (System.nanoTime() - start) / 1_000_000.0
                }.sorted()
            } finally {
                image.close()
            }
        }
        return mapOf(
            "medianMs" to (samples[24] + samples[25]) / 2,
            "p95Ms" to samples[47],
            "device" to Build.MODEL,
            "android" to Build.VERSION.RELEASE,
            "width" to width,
            "height" to height,
        )
    }

    private fun createDetector(): ObjectDetector {
        val options = ObjectDetector.ObjectDetectorOptions.builder()
            .setBaseOptions(BaseOptions.builder().setModelAssetPath(MODEL).build())
            .setScoreThreshold(0.35f)
            .setMaxResults(10)
            .build()
        return ObjectDetector.createFromOptions(this, options)
    }

    private fun analyze(bitmap: Bitmap): Map<String, Any> {
        assets.open(MODEL).close()
        val width = bitmap.width
        val height = bitmap.height
        val preview = ByteArrayOutputStream().use { stream ->
            check(bitmap.compress(Bitmap.CompressFormat.JPEG, 88, stream))
            stream.toByteArray()
        }
        val detections = createDetector().use { detector ->
            val image = BitmapImageBuilder(bitmap).build()
            try {
                detector.detect(image).detections().mapNotNull { detection ->
                    val category = detection.categories().firstOrNull() ?: return@mapNotNull null
                    val bounds = detection.boundingBox()
                    val left = (bounds.left.toDouble() / width).coerceIn(0.0, 1.0)
                    val top = (bounds.top.toDouble() / height).coerceIn(0.0, 1.0)
                    val right = (bounds.right.toDouble() / width).coerceIn(0.0, 1.0)
                    val bottom = (bounds.bottom.toDouble() / height).coerceIn(0.0, 1.0)
                    if (left >= right || top >= bottom) return@mapNotNull null
                    mapOf(
                        "left" to left, "top" to top, "right" to right, "bottom" to bottom,
                        "label" to category.categoryName().ifBlank { "Object" },
                        "score" to category.score().toDouble(),
                    )
                }
            } finally {
                image.close()
            }
        }
        return mapOf("width" to width, "height" to height, "image" to preview, "detections" to detections)
    }

    @Suppress("DEPRECATION")
    private fun decodePhoto(uri: Uri): Bitmap =
        if (Build.VERSION.SDK_INT >= 28) {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(contentResolver, uri)) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val longest = max(info.size.width, info.size.height)
                if (longest > 1280) {
                    decoder.setTargetSize(
                        max(1, (info.size.width * 1280L / longest).toInt()),
                        max(1, (info.size.height * 1280L / longest).toInt()),
                    )
                }
            }
        } else {
            MediaStore.Images.Media.getBitmap(contentResolver, uri)
        }

    override fun onDestroy() {
        pending = null
        pendingExport = null
        cameraPhoto?.delete()
        cameraPhoto = null
        analysis.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val PICK_PHOTO = 410
        const val TAKE_PHOTO = 411
        const val BENCHMARK_PHOTO = 413
        const val EXPORT_ASSESSMENT = 412
        const val MODEL = "efficientdet_lite0.tflite"
    }
}
