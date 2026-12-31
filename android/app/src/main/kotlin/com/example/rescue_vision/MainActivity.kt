package com.example.rescue_vision

import android.Manifest
import android.app.Activity
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Build
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Log
import androidx.core.content.FileProvider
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
    private var pendingYolo = false
    private var pendingBuilding: YoloModelConfig? = null
    private var cameraPhoto: File? = null
    private var pendingExport: Pair<MethodChannel.Result, String>? = null

    private val locationManager by lazy { getSystemService(LOCATION_SERVICE) as LocationManager }
    private val locationHandler = Handler(Looper.getMainLooper())
    private var locationResult: MethodChannel.Result? = null
    private var gpsListener: LocationListener? = null
    private val gpsTimeout = Runnable {
        failLocation("No GPS fix yet. Try again outdoors or save without a location.")
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rescue_vision/detector")
            .setMethodCallHandler { call, result ->
                when {
                    call.method == "openLiveDetection" -> {
                        if (pending != null || pendingExport != null) {
                            result.error("busy", "Another action is already in progress.", null)
                            return@setMethodCallHandler
                        }
                        pending = result
                        try {
                            val folder = File(cacheDir, "camera").apply { mkdirs() }
                            val photo = File.createTempFile("live-", ".jpg", folder)
                            cameraPhoto = photo
                            val intent = Intent(this, LiveDetectionActivity::class.java)
                                .putExtra(LiveDetectionActivity.EXTRA_CAPTURE_PATH, photo.absolutePath)
                                .putExtra(LiveDetectionActivity.EXTRA_USE_YOLO, call.argument<String>("model") == "yolov8n")
                            startActivityForResult(intent, LIVE_FRAME)
                        } catch (_: Exception) {
                            cameraPhoto?.delete()
                            cameraPhoto = null
                            pending = null
                            result.error("live_camera", "Could not open live detection.", null)
                        }
                    }
                    call.method == "photoDiagnosticsBuildingModels" -> {
                        val models = assets.list("").orEmpty()
                        result.success(YoloModelConfig.entries.filter { it.building && it.asset in models }.map {
                            mapOf("id" to it.id, "name" to it.displayName,
                                "confidencePercent" to it.confidencePercent, "nmsIou" to it.nmsIou)
                        })
                    }
                    call.method == "photoDiagnosticsHasYolo" -> {
                        val models = assets.list("").orEmpty()
                        result.success(YoloModelConfig.COCO.asset in models && YoloModelConfig.COCO_LABELS in models)
                    }
                    call.method == "assessmentLocation" -> requestAssessmentLocation(result)
                    call.method == "exportAssessment" -> exportAssessment(call, result)
                    call.method == "assessmentDirectory" -> result.success(noBackupFilesDir.resolve("assessments").path)
                    call.method !in setOf("pickAndAnalyze", "captureAndAnalyze", "benchmarkPhoto", "diagnosticPhoto", "diagnosticsBatch") -> result.notImplemented()
                    pending != null || pendingExport != null -> result.error("busy", "Another action is already in progress.", null)
                    else -> {
                        val useCamera = call.method == "captureAndAnalyze"
                        pending = result
                        pendingYolo = call.argument<String>("model") == "yolov8n"
                        pendingBuilding = if (call.method in setOf("diagnosticPhoto", "diagnosticsBatch")) {
                            val model = call.argument<String>("model")
                            YoloModelConfig.entries.firstOrNull { it.building && it.id == model }
                        } else null
                        try {
                            if (useCamera) {
                                if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
                                    launchStillCamera()
                                } else {
                                    requestPermissions(arrayOf(Manifest.permission.CAMERA), STILL_CAMERA_PERMISSION)
                                }
                            } else {
                                startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = "image/*"
                                    if (call.method == "diagnosticsBatch") putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                                }, when (call.method) {
                                    "benchmarkPhoto" -> BENCHMARK_PHOTO
                                    "diagnosticPhoto" -> DIAGNOSTIC_PHOTO
                                    "diagnosticsBatch" -> DIAGNOSTIC_BATCH
                                    else -> PICK_PHOTO
                                })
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
        if (requestCode != PICK_PHOTO && requestCode != TAKE_PHOTO && requestCode != BENCHMARK_PHOTO && requestCode != LIVE_FRAME && requestCode != DIAGNOSTIC_PHOTO && requestCode != DIAGNOSTIC_BATCH) return
        val result = pending ?: return
        val useYolo = pendingYolo
        val useBuilding = pendingBuilding
        pendingYolo = false
        pendingBuilding = null
        val uri = data?.data
        val returnsCameraPhoto = requestCode == TAKE_PHOTO || requestCode == LIVE_FRAME
        val photo = if (returnsCameraPhoto) cameraPhoto else null
        if (returnsCameraPhoto) cameraPhoto = null
        if (resultCode != Activity.RESULT_OK) {
            photo?.delete()
            pending = null
            result.success(null)
            return
        }
        val batch = if (requestCode == DIAGNOSTIC_BATCH) {
            val clip = data?.clipData
            if (clip == null) listOfNotNull(uri)
            else (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri }.distinct()
        } else emptyList()
        if (requestCode == DIAGNOSTIC_BATCH && batch.size !in 1..20) {
            pending = null
            result.error("batch_size", "Choose between 1 and 20 photos.", null)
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
                    analyze(bitmap, useYolo)
                } else if (requestCode == LIVE_FRAME) {
                    val captured = photo?.takeIf { it.length() > 0 }
                        ?: throw FileNotFoundException("The live frame was not captured.")
                    val threshold = data?.getDoubleExtra(LiveDetectionActivity.EXTRA_THRESHOLD, 0.35) ?: 0.35
                    analyze(
                        decodePhoto(FileProvider.getUriForFile(this, "$packageName.camera", captured)),
                        data?.getBooleanExtra(LiveDetectionActivity.EXTRA_USE_YOLO, false) == true,
                    ) +
                        ("confidenceThreshold" to threshold.coerceIn(0.35, 1.0))
                } else if (requestCode == DIAGNOSTIC_BATCH) {
                    PhotoDetector(this, useYolo, maxResults = 30, buildingModel = useBuilding).use { runDiagnosticsBatch(batch, it) }
                } else if (requestCode == DIAGNOSTIC_PHOTO) {
                    val selected = uri ?: throw FileNotFoundException("No photo selected.")
                    PhotoDetector(this, useYolo, maxResults = 30, buildingModel = useBuilding).use { diagnosePhoto(selected, photoName(selected, "Photo"), it) }
                } else if (requestCode == BENCHMARK_PHOTO) {
                    benchmark(uri ?: throw FileNotFoundException("No photo selected."), useYolo)
                } else {
                    analyze(decodePhoto(uri ?: throw FileNotFoundException("No photo selected.")), useYolo)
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
                        else if (requestCode == DIAGNOSTIC_PHOTO) "Could not complete the photo diagnostics."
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

    private fun photoName(uri: Uri, fallback: String): String =
        runCatching {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor -> if (cursor.moveToFirst()) cursor.getString(0) else null }
        }.getOrNull()?.takeIf { it.isNotBlank() } ?: fallback

    private fun diagnosePhoto(uri: Uri, name: String, detector: PhotoDetector): Map<String, Any> {
        val bitmap = decodePhoto(uri)
        try {
            return runPhotoDiagnostics(bitmap, detector) + ("fileName" to name)
        } finally {
            bitmap.recycle()
        }
    }


    private fun runDiagnosticsBatch(uris: List<Uri>, detector: PhotoDetector): Map<String, Any> {
        val photos = mutableListOf<Map<String, Any>>()
        val failures = mutableListOf<Map<String, Any>>()
        uris.forEachIndexed { index, uri ->
            val name = photoName(uri, "Photo ${index + 1}")
            try {
                photos.add(diagnosePhoto(uri, name, detector))
            } catch (error: Exception) {
                Log.w("RescueVision", "Could not analyze a photo in the batch", error)
                failures.add(mapOf("fileName" to name, "reason" to "Could not analyze photo"))
            }
        }
        return mapOf("photos" to photos, "failures" to failures)
    }

    private fun benchmark(uri: Uri, useYolo: Boolean): Map<String, Any> {
        val bitmap = decodePhoto(uri)
        try {
            return PhotoDetector(this, useYolo).use { detector ->
                val samples = detector.withInput(bitmap) { detect ->
                    repeat(10) { detect() }
                    List(50) {
                        val start = System.nanoTime()
                        detect()
                        (System.nanoTime() - start) / 1_000_000.0
                    }
                }
                val sorted = samples.sorted()
                mapOf(
                    "model" to detector.model,
                    "medianMs" to (sorted[24] + sorted[25]) / 2,
                    "p95Ms" to sorted[47],
                    "samplesMs" to samples,
                    "warmupRuns" to 10,
                    "device" to Build.MODEL,
                    "android" to Build.VERSION.RELEASE,
                    "width" to bitmap.width,
                    "height" to bitmap.height,
                )
            }
        } finally {
            bitmap.recycle()
        }
    }

    private fun analyze(bitmap: Bitmap, useYolo: Boolean): Map<String, Any> {
        try {
            val width = bitmap.width
            val height = bitmap.height
            val preview = ByteArrayOutputStream().use { stream ->
                check(bitmap.compress(Bitmap.CompressFormat.JPEG, 88, stream))
                stream.toByteArray()
            }
            return PhotoDetector(this, useYolo).use { detector ->
                val detections = detector.detect(bitmap).mapNotNull { finding ->
                    val bounds = finding.box
                    val left = (bounds.left.toDouble() / width).coerceIn(0.0, 1.0)
                    val top = (bounds.top.toDouble() / height).coerceIn(0.0, 1.0)
                    val right = (bounds.right.toDouble() / width).coerceIn(0.0, 1.0)
                    val bottom = (bounds.bottom.toDouble() / height).coerceIn(0.0, 1.0)
                    if (left >= right || top >= bottom) return@mapNotNull null
                    mapOf(
                        "left" to left, "top" to top, "right" to right, "bottom" to bottom,
                        "label" to finding.label, "score" to finding.score.toDouble(),
                    )
                }
                mapOf(
                    "model" to detector.model, "width" to width, "height" to height,
                    "image" to preview, "detections" to detections,
                )
            }
        } finally {
            bitmap.recycle()
        }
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

    private fun launchStillCamera() {
        val folder = File(cacheDir, "camera").apply { mkdirs() }
        val photo = File.createTempFile("capture-", ".jpg", folder)
        cameraPhoto = photo
        val uri = FileProvider.getUriForFile(this, "$packageName.camera", photo)
        startActivityForResult(Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
            putExtra(MediaStore.EXTRA_OUTPUT, uri)
            clipData = ClipData.newRawUri("Capture photo", uri)
            addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }, TAKE_PHOTO)
    }

    private fun requestAssessmentLocation(result: MethodChannel.Result) {
        if (locationResult != null) {
            result.error("location_busy", "A location request is already in progress.", null)
            return
        }
        locationResult = result
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(
                arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION),
                LOCATION_PERMISSION,
            )
            return
        }
        startGpsFix()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == STILL_CAMERA_PERMISSION) {
            val result = pending ?: return
            if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
                try {
                    launchStillCamera()
                } catch (_: Exception) {
                    cameraPhoto?.delete()
                    cameraPhoto = null
                    pending = null
                    result.error("camera", "Could not open the camera.", null)
                }
            } else {
                pending = null
                result.error("camera_permission", "Camera access was denied. You can still choose a photo.", null)
            }
            return
        }
        if (requestCode != LOCATION_PERMISSION || locationResult == null) return
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED) {
            startGpsFix()
        } else {
            failLocation("Precise location permission was not granted. You can save without a location.")
        }
    }

    @Suppress("DEPRECATION")
    private fun startGpsFix() {
        try {
            if (!locationManager.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                failLocation("GPS is turned off. You can save without a location.")
                return
            }
            val listener = object : LocationListener {
                override fun onLocationChanged(location: Location) {
                    val result = locationResult ?: return
                    clearLocationRequest()
                    result.success(mapOf(
                        "latitude" to location.latitude,
                        "longitude" to location.longitude,
                        "accuracyMeters" to if (location.hasAccuracy()) location.accuracy.toDouble() else null,
                        "source" to LocationManager.GPS_PROVIDER,
                    ))
                }
                override fun onProviderDisabled(provider: String) {
                    failLocation("GPS was turned off. You can save without a location.")
                }
                override fun onProviderEnabled(provider: String) {}
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
            }
            gpsListener = listener
            locationHandler.postDelayed(gpsTimeout, 20_000)
            locationManager.requestLocationUpdates(
                LocationManager.GPS_PROVIDER, 0L, 0f, listener, Looper.getMainLooper(),
            )
        } catch (_: Exception) {
            failLocation("Could not get a GPS location. You can save without it.")
        }
    }

    private fun failLocation(message: String) {
        val result = locationResult
        clearLocationRequest()
        result?.error("location_unavailable", message, null)
    }

    private fun clearLocationRequest() {
        locationHandler.removeCallbacks(gpsTimeout)
        gpsListener?.let { listener -> runCatching { locationManager.removeUpdates(listener) } }
        gpsListener = null
        locationResult = null
    }

    override fun onDestroy() {
        clearLocationRequest()
        pending = null
        pendingExport = null
        cameraPhoto?.delete()
        cameraPhoto = null
        analysis.shutdown()
        super.onDestroy()
    }

    private companion object {
        const val LOCATION_PERMISSION = 414
        const val STILL_CAMERA_PERMISSION = 415
        const val LIVE_FRAME = 416
        const val PICK_PHOTO = 410
        const val TAKE_PHOTO = 411
        const val BENCHMARK_PHOTO = 413
        const val DIAGNOSTIC_PHOTO = 417
        const val DIAGNOSTIC_BATCH = 418
        const val EXPORT_ASSESSMENT = 412
    }
}

internal const val BASELINE_MODEL_ASSET = "efficientdet_lite0.tflite"

internal fun createBaselineDetector(context: Context, maxResults: Int = 10): ObjectDetector {
    val options = ObjectDetector.ObjectDetectorOptions.builder()
        .setBaseOptions(BaseOptions.builder().setModelAssetPath(BASELINE_MODEL_ASSET).build())
        .setScoreThreshold(0.35f)
        .setMaxResults(maxResults)
        .build()
    return ObjectDetector.createFromOptions(context, options)
}
