package com.example.rescue_vision

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.os.Bundle
import android.os.SystemClock
import android.util.Log
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.SeekBar
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.content.ContextCompat
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.tasks.vision.objectdetector.ObjectDetector
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.min

class LiveDetectionActivity : ComponentActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private var provider: ProcessCameraProvider? = null
    private var analysisUseCase: ImageAnalysis? = null
    private var detector: ObjectDetector? = null
    private var lastFrame = -200L
    @Volatile private var stopped = false
    private lateinit var preview: DetectionView
    private lateinit var status: TextView
    private lateinit var capture: Button
    @Volatile private var savingFrame = false
    @Volatile private var paused = false
    private var minimumConfidence = 35
    private lateinit var pause: Button

    private val permission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) startCamera() else status.text = "Camera permission is needed for live detection."
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        preview = DetectionView(this)
        status = TextView(this).apply {
            setTextColor(Color.WHITE)
            text = "Starting offline camera…"
            textSize = 16f
        }
        capture = Button(this).apply {
            text = "Analyze this frame"
            isEnabled = false
            setOnClickListener { captureFrame() }
        }
        pause = Button(this).apply {
            text = "Pause"
            isEnabled = false
            setOnClickListener {
                paused = !paused
                text = if (paused) "Resume" else "Pause"
                showStatus()
            }
        }
        val thresholdLabel = TextView(this).apply {
            text = "Minimum confidence: 35%"
            setTextColor(Color.WHITE)
        }
        val threshold = SeekBar(this).apply {
            max = 65
            contentDescription = "Minimum detection confidence"
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(bar: SeekBar, value: Int, fromUser: Boolean) {
                    minimumConfidence = 35 + value
                    preview.minimumConfidence = minimumConfidence
                    thresholdLabel.text = "Minimum confidence: $minimumConfidence%"
                    if (preview.currentFrame != null && !savingFrame) showStatus()
                }

                override fun onStartTrackingTouch(bar: SeekBar) {}
                override fun onStopTrackingTouch(bar: SeekBar) {}
            })
        }
        val done = Button(this).apply {
            text = "Back to Rescue Vision"
            setOnClickListener { finish() }
        }
        setContentView(LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.rgb(16, 18, 20))
            val inset = (16 * resources.displayMetrics.density).toInt()
            setPadding(inset, inset, inset, inset)
            addView(status)
            addView(preview, LinearLayout.LayoutParams(-1, 0, 1f))
            addView(thresholdLabel)
            addView(threshold)
            addView(pause)
            addView(capture)
            addView(done)
            setOnApplyWindowInsetsListener { view, insets ->
                @Suppress("DEPRECATION")
                view.setPadding(
                    inset + insets.systemWindowInsetLeft,
                    inset + insets.systemWindowInsetTop,
                    inset + insets.systemWindowInsetRight,
                    inset + insets.systemWindowInsetBottom,
                )
                insets
            }
        })
        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            startCamera()
        } else {
            permission.launch(Manifest.permission.CAMERA)
        }
    }

    @Suppress("DEPRECATION")
    private fun startCamera() {
        val future = ProcessCameraProvider.getInstance(this)
        future.addListener({
            if (stopped || isFinishing) return@addListener
            try {
                val cameraProvider = future.get()
                provider = cameraProvider
                val useCase = ImageAnalysis.Builder()
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                    .setTargetRotation(windowManager.defaultDisplay.rotation)
                    .build()
                analysisUseCase = useCase
                useCase.setAnalyzer(worker, ::analyzeFrame)
                cameraProvider.bindToLifecycle(this, CameraSelector.DEFAULT_BACK_CAMERA, useCase)
            } catch (error: Exception) {
                reportFailure("Could not start the rear camera.", error)
            }
        }, ContextCompat.getMainExecutor(this))
    }

    private fun analyzeFrame(frame: ImageProxy) {
        try {
            val now = SystemClock.elapsedRealtime()
            if (stopped || savingFrame || paused || now - lastFrame < 200) return
            lastFrame = now

            val source = frame.toBitmap()
            val angle = frame.imageInfo.rotationDegrees
            val upright = if (angle == 0) source else Bitmap.createBitmap(
                source, 0, 0, source.width, source.height,
                Matrix().apply { postRotate(angle.toFloat()) }, true,
            )
            val engine = detector ?: createBaselineDetector(this).also { detector = it }
            val display = checkNotNull(upright.copy(Bitmap.Config.ARGB_8888, false))
            val input = BitmapImageBuilder(upright).build()
            val detections = try {
                engine.detect(input).detections().mapNotNull { finding ->
                    val category = finding.categories().firstOrNull() ?: return@mapNotNull null
                    LiveBox(RectF(finding.boundingBox()), category.categoryName(),
                        category.score())
                }
            } finally {
                input.close()
            }
            runOnUiThread {
                if (stopped || isFinishing) return@runOnUiThread
                if (savingFrame || paused) return@runOnUiThread
                preview.show(display, detections)
                capture.isEnabled = true
                pause.isEnabled = true
                showStatus()
            }
        } catch (error: Exception) {
            reportFailure("Could not run live detection. Return to try photo analysis.", error)
        } finally {
            frame.close()
        }
    }

    private fun showStatus() {
        val mode = if (paused) "Paused" else "Live Detection"
        status.text = "$mode · ${preview.visibleCount} detections"
    }

    private fun captureFrame() {
        val bitmap = preview.currentFrame ?: return
        val path = intent.getStringExtra(EXTRA_CAPTURE_PATH)
        if (path == null) {
            status.text = "Could not open the frame for review."
            return
        }

        capture.isEnabled = false
        pause.isEnabled = false
        savingFrame = true
        status.text = "Preparing frame for Image Analysis…"
        worker.execute {
            val written = runCatching {
                File(path).outputStream().use { output ->
                    check(bitmap.compress(Bitmap.CompressFormat.JPEG, 92, output))
                }
            }
            runOnUiThread {
                if (stopped || isFinishing) return@runOnUiThread
                written.fold(
                    onSuccess = {
                        setResult(RESULT_OK, Intent().putExtra(EXTRA_THRESHOLD, minimumConfidence / 100.0))
                        finish()
                    },
                    onFailure = { error ->
                        Log.w("RescueVision", "Could not prepare live frame", error)
                        savingFrame = false
                        capture.isEnabled = true
                        pause.isEnabled = true
                        status.text = "Could not prepare this frame. Try again."
                    },
                )
            }
        }
    }

    private fun reportFailure(message: String, error: Exception) {
        Log.w("RescueVision", message, error)
        runOnUiThread {
            if (!stopped && !isFinishing) {
                analysisUseCase?.clearAnalyzer()
                status.text = message
            }
        }
    }

    override fun onDestroy() {
        stopped = true
        analysisUseCase?.let { useCase ->
            useCase.clearAnalyzer()
            provider?.unbind(useCase)
        }
        worker.execute { detector?.close() }
        worker.shutdown()
        super.onDestroy()
    }

    companion object {
        const val EXTRA_CAPTURE_PATH = "liveCapturePath"
        const val EXTRA_THRESHOLD = "liveThreshold"
    }
}

private data class LiveBox(val bounds: RectF, val label: String, val confidence: Float)

private class DetectionView(context: Context) : View(context) {
    private var frame: Bitmap? = null
    val currentFrame: Bitmap? get() = frame
    private var boxes = emptyList<LiveBox>()
    var minimumConfidence = 35
        set(value) {
            field = value
            invalidate()
        }
    val visibleCount: Int get() = boxes.count(::isVisible)

    private fun isVisible(box: LiveBox): Boolean =
        box.confidence + 0.0000001f >= minimumConfidence / 100f
    private val photoPaint = Paint(Paint.FILTER_BITMAP_FLAG)
    private val boxPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(81, 227, 186)
        style = Paint.Style.STROKE
        strokeWidth = 2 * resources.displayMetrics.density
    }
    private val labelPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textSize = 14 * resources.displayMetrics.scaledDensity
    }
    private val labelBackground = Paint().apply { color = Color.BLACK }

    fun show(bitmap: Bitmap, detections: List<LiveBox>) {
        frame = bitmap
        boxes = detections
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val image = frame ?: return
        val scale = min(width.toFloat() / image.width, height.toFloat() / image.height)
        val left = (width - image.width * scale) / 2
        val top = (height - image.height * scale) / 2
        val imageRect = RectF(left, top, left + image.width * scale, top + image.height * scale)
        canvas.drawBitmap(image, null, imageRect, photoPaint)
        canvas.save()
        canvas.clipRect(imageRect)
        for (box in boxes) {
            if (!isVisible(box)) continue
            val bounds = RectF(
                left + box.bounds.left * scale, top + box.bounds.top * scale,
                left + box.bounds.right * scale, top + box.bounds.bottom * scale,
            )
            canvas.drawRect(bounds, boxPaint)
            val text = "${box.label} ${(box.confidence * 100).toInt()}%"
            val labelX = bounds.left.coerceAtLeast(left)
            val labelY = (bounds.top - labelPaint.ascent()).coerceAtLeast(top - labelPaint.ascent())
            canvas.drawRect(labelX, labelY + labelPaint.ascent(),
                labelX + labelPaint.measureText(text), labelY + labelPaint.descent(), labelBackground)
            canvas.drawText(text, labelX, labelY, labelPaint)
        }
        canvas.restore()
    }
}
