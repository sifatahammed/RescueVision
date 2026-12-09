package com.example.rescue_vision

import android.Manifest
import android.app.AlertDialog
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.TextView
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.content.ContextCompat
import java.io.File
import java.text.DateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.math.ceil
import kotlin.math.min

class LiveDetectionActivity : ComponentActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private var provider: ProcessCameraProvider? = null
    private var analysisUseCase: ImageAnalysis? = null
    private var detector: PhotoDetector? = null
    private val useYolo by lazy { intent.getBooleanExtra(EXTRA_USE_YOLO, false) }
    private val modelName by lazy { detectorModelName(useYolo) }
    private var lastFrame = -200L
    @Volatile private var stopped = false
    private lateinit var preview: DetectionView
    private lateinit var status: TextView
    private lateinit var capture: Button
    @Volatile private var savingFrame = false
    @Volatile private var paused = false
    private var minimumConfidence = 35
    private lateinit var pause: Button
    private lateinit var benchmarkButton: Button
    private lateinit var copyBenchmark: Button
    private lateinit var benchmarkStatus: TextView
    private val benchmarkHandler = Handler(Looper.getMainLooper())
    private val benchmarkSamples = mutableListOf<Pair<Long, Double>>()
    private var benchmarkStart: Long? = null
    private var benchmarkSummary: String? = null
    private var benchmarkCsv: String? = null
    private var pendingBenchmarkExport: String? = null
    private lateinit var saveBenchmark: Button
    private var benchmarkStartedAtEpochMs = 0L
    private val countdownTask = Runnable { updateBenchmarkCountdown() }
    private val sessionRuns = mutableListOf<LiveBenchmarkRun>()
    private lateinit var runHistory: Button
    private val finishBenchmarkTask = Runnable { finishBenchmark() }

    private val createBenchmarkDocument = registerForActivityResult(
        ActivityResultContracts.CreateDocument("text/csv"),
    ) { uri ->
        val content = pendingBenchmarkExport
        pendingBenchmarkExport = null
        if (uri != null && content != null) {
            worker.execute {
                val saved = runCatching {
                    val output = checkNotNull(contentResolver.openOutputStream(uri, "wt"))
                    output.use { it.write(content.toByteArray(Charsets.UTF_8)) }
                }
                runOnUiThread {
                    if (!stopped && !isFinishing) {
                        val message = if (saved.isSuccess) "Live benchmark CSV saved."
                            else "Could not save the live benchmark CSV."
                        Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
                    }
                }
            }
        }
    }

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
                updateControls()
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
        benchmarkStatus = TextView(this).apply {
            text = "Live benchmark · 15 seconds"
            setTextColor(Color.WHITE)
        }
        benchmarkButton = Button(this).apply {
            text = "Run benchmark"
            isEnabled = false
            setOnClickListener { if (benchmarkStart == null) beginBenchmark() else cancelBenchmark() }
        }
        copyBenchmark = Button(this).apply {
            text = "Copy results"
            isEnabled = false
            setOnClickListener {
                val summary = benchmarkSummary ?: return@setOnClickListener
                copyReport(summary)
            }
        }
        saveBenchmark = Button(this).apply {
            text = "Save CSV"
            isEnabled = false
            setOnClickListener {
                benchmarkCsv?.let { saveBenchmarkReport(it, "rescue-vision-live") }
            }
        }
        val benchmarkActions = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            addView(benchmarkButton, LinearLayout.LayoutParams(0, -2, 1f))
            addView(copyBenchmark, LinearLayout.LayoutParams(0, -2, 1f))
            addView(saveBenchmark, LinearLayout.LayoutParams(0, -2, 1f))
        }
        runHistory = Button(this).apply {
            text = "Session runs"
            isEnabled = false
            setOnClickListener { showRunHistory() }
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
            addView(benchmarkStatus)
            addView(benchmarkActions)
            addView(runHistory)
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
            val detectorMs: Double
            val detections: List<LiveBox>
            val display: Bitmap
            try {
                val engine = detector ?: PhotoDetector(this, useYolo).also { detector = it }
                val timer = System.nanoTime()
                val inference = engine.detect(upright)
                detectorMs = (System.nanoTime() - timer) / 1_000_000.0
                detections = inference.map { LiveBox(RectF(it.box), it.label, it.score) }
                display = checkNotNull(upright.copy(Bitmap.Config.ARGB_8888, false))
            } finally {
                if (upright !== source) upright.recycle()
                source.recycle()
            }
            runOnUiThread {
                if (stopped || isFinishing || savingFrame || paused) {
                    display.recycle()
                    return@runOnUiThread
                }
                preview.show(display, detections)
                recordBenchmarkFrame(now, SystemClock.elapsedRealtime(), detectorMs)
                updateControls()
                showStatus()
            }
        } catch (error: Exception) {
            reportFailure("Could not run live detection. Return to try photo analysis.", error)
        } finally {
            frame.close()
        }
    }

    private fun updateControls() {
        val hasFrame = preview.currentFrame != null
        val busy = savingFrame || benchmarkStart != null
        capture.isEnabled = hasFrame && !busy
        pause.isEnabled = hasFrame && !busy
        val measuring = benchmarkStart != null
        val action = if (measuring) "Cancel benchmark" else "Run benchmark"
        if (benchmarkButton.text != action) benchmarkButton.text = action
        benchmarkButton.isEnabled = measuring || (hasFrame && !busy && !paused)
        runHistory.isEnabled = sessionRuns.isNotEmpty() && !busy
        copyBenchmark.isEnabled = benchmarkSummary != null && !busy
        saveBenchmark.isEnabled = benchmarkCsv != null && !busy
    }

    private fun beginBenchmark() {
        if (paused || savingFrame || benchmarkStart != null) return
        benchmarkSamples.clear()
        benchmarkStart = SystemClock.elapsedRealtime() + BENCHMARK_WARMUP_MS
        benchmarkStartedAtEpochMs = System.currentTimeMillis() + BENCHMARK_WARMUP_MS
        updateControls()
        updateBenchmarkCountdown()
        benchmarkHandler.postDelayed(finishBenchmarkTask, BENCHMARK_WARMUP_MS + BENCHMARK_DURATION_MS)
    }

    private fun recordBenchmarkFrame(started: Long, finished: Long, detectorMs: Double) {
        val beginning = benchmarkStart ?: return
        if (started >= beginning && finished <= beginning + BENCHMARK_DURATION_MS) {
            benchmarkSamples.add((finished - beginning) to detectorMs)
        }
    }

    private fun finishBenchmark() {
        if (benchmarkStart == null) return
        benchmarkHandler.removeCallbacks(countdownTask)
        benchmarkStart = null
        val readings = benchmarkSamples.map { it.second }.sorted()
        if (readings.isEmpty()) {
            benchmarkStatus.text = "No frames completed. Run the benchmark again with the camera active."
            updateControls()
            return
        }

        val count = readings.size
        val fps = count * 1000.0 / BENCHMARK_DURATION_MS
        val median = (readings[(count - 1) / 2] + readings[count / 2]) / 2.0
        val p95 = readings[ceil(count * 0.95).toInt() - 1]
        val display = String.format(
            Locale.US, "%.1f analyzed FPS · %d frames\nDetector: median %.1f ms · p95 %.1f ms",
            fps, count, median, p95,
        )
        val frame = preview.currentFrame
        sessionRuns.add(LiveBenchmarkRun(benchmarkStartedAtEpochMs, frame?.width, frame?.height, fps, count, median, p95))
        benchmarkStatus.text = "Run ${sessionRuns.size} · $display"
        benchmarkSummary = "Rescue Vision live benchmark · $modelName (CPU)\n" +
            "${Build.MODEL} · Android ${Build.VERSION.RELEASE}\n" +
            "3-second warm-up · 15-second run · live processing capped at 5 FPS\n" +
            (frame?.let { "${it.width} × ${it.height} analyzed pixels\n" } ?: "") + display
        val details = listOf(
            benchmarkStartedAtEpochMs, modelName, "CPU", Build.MODEL,
            Build.VERSION.RELEASE, frame?.width, frame?.height,
            BENCHMARK_WARMUP_MS, BENCHMARK_DURATION_MS, 5, count, fps, median, p95,
        )
        benchmarkCsv = buildString {
            appendLine("measurement_start_epoch_ms,model,delegate,device,android,width,height,warmup_ms,duration_ms,fps_cap,frames,analyzed_fps,median_detector_ms,p95_detector_ms,frame_index,elapsed_ms,detector_ms")
            benchmarkSamples.forEachIndexed { index, (elapsed, latency) ->
                appendLine((details + listOf(index + 1, elapsed, latency)).joinToString(",") { value ->
                    val text = value?.toString().orEmpty().replace("\"", "\"\"")
                    "\"$text\""
                })
            }
        }
        updateControls()
    }

    private fun cancelBenchmark() {
        if (benchmarkStart == null) return
        benchmarkHandler.removeCallbacks(countdownTask)
        benchmarkHandler.removeCallbacks(finishBenchmarkTask)
        benchmarkStart = null
        benchmarkSamples.clear()
        benchmarkStatus.text = "Benchmark cancelled. Run it again with the camera active."
        updateControls()
    }

    private fun updateBenchmarkCountdown() {
        val start = benchmarkStart ?: return
        val now = SystemClock.elapsedRealtime()
        val remaining = if (now < start) start - now else start + BENCHMARK_DURATION_MS - now
        val seconds = (remaining.coerceAtLeast(0) + 999) / 1000
        benchmarkStatus.text = if (now < start) "Warming up · ${seconds}s"
            else "Measuring · ${seconds}s · ${benchmarkSamples.size} frames"
        if (remaining > 0) benchmarkHandler.postDelayed(countdownTask, 250)
    }

    private fun showRunHistory() {
        if (sessionRuns.isEmpty()) return
        val report = buildString {
            appendLine("$modelName (CPU)")
            appendLine("${Build.MODEL} · Android ${Build.VERSION.RELEASE}")
            appendLine("3-second warm-up · 15-second measurement · 5 FPS cap")
            appendLine()
            sessionRuns.forEachIndexed { index, run ->
                appendLine(String.format(
                    Locale.US,
                    "Run %d: %.1f FPS · %d frames · median %.1f ms · p95 %.1f ms",
                    index + 1, run.fps, run.frames, run.median, run.p95,
                ))
                val time = DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.MEDIUM)
                    .format(Date(run.startEpochMs))
                val size = if (run.width != null && run.height != null) " · ${run.width} × ${run.height} px" else ""
                appendLine("  $time$size")
            }
            if (sessionRuns.size > 1) {
                appendLine()
                appendLine(String.format(
                    Locale.US,
                    "Across runs: %.1f–%.1f FPS · run medians %.1f–%.1f ms · run p95s %.1f–%.1f ms",
                    sessionRuns.minOf { it.fps }, sessionRuns.maxOf { it.fps },
                    sessionRuns.minOf { it.median }, sessionRuns.maxOf { it.median },
                    sessionRuns.minOf { it.p95 }, sessionRuns.maxOf { it.p95 },
                ))
            }
        }.trimEnd()
        val dialog = AlertDialog.Builder(this)
            .setTitle("Live benchmark session")
            .setPositiveButton("Copy session") { _, _ -> copyReport(report) }
            .setNeutralButton("Save CSV") { _, _ ->
                saveBenchmarkReport(sessionCsv(), "rescue-vision-live-session")
            }
            .setNegativeButton("Close", null)
            .create()
        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            val inset = (24 * resources.displayMetrics.density).toInt()
            setPadding(inset, inset / 2, inset, 0)
            addView(TextView(this@LiveDetectionActivity).apply {
                text = report
                setTextIsSelectable(true)
            })
            addView(Button(this@LiveDetectionActivity).apply {
                text = "Clear session"
                setOnClickListener {
                    dialog.dismiss()
                    confirmClearSession()
                }
            })
        }
        dialog.setView(ScrollView(this).apply { addView(panel) })
        dialog.show()
    }

    private fun saveBenchmarkReport(content: String, prefix: String) {
        if (pendingBenchmarkExport != null) return
        pendingBenchmarkExport = content
        try {
            createBenchmarkDocument.launch("$prefix-${System.currentTimeMillis()}.csv")
        } catch (_: Exception) {
            pendingBenchmarkExport = null
            Toast.makeText(this, "Could not open the save dialog.", Toast.LENGTH_SHORT).show()
        }
    }

    private fun csvRow(values: List<Any?>): String = values.joinToString(",") { value ->
        val escaped = value?.toString().orEmpty().replace("\"", "\"\"")
        "\"$escaped\""
    }

    private fun sessionCsv(): String = buildString {
        appendLine("run,measurement_start_epoch_ms,model,delegate,device,android,width,height,warmup_ms,duration_ms,fps_cap,frames,analyzed_fps,median_detector_ms,p95_detector_ms")
        sessionRuns.forEachIndexed { index, run ->
            appendLine(csvRow(listOf(
                index + 1, run.startEpochMs, modelName, "CPU",
                Build.MODEL, Build.VERSION.RELEASE, run.width, run.height,
                BENCHMARK_WARMUP_MS, BENCHMARK_DURATION_MS, 5,
                run.frames, run.fps, run.median, run.p95,
            )))
        }
    }

    private fun confirmClearSession() {
        AlertDialog.Builder(this)
            .setTitle("Clear session runs?")
            .setMessage("Removes the runs from this screen. Previously exported files are kept.")
            .setPositiveButton("Clear") { _, _ ->
                sessionRuns.clear()
                benchmarkSummary = null
                benchmarkCsv = null
                benchmarkStatus.text = "Live benchmark · 15 seconds"
                updateControls()
            }
            .setNegativeButton("Cancel", null)
            .show()
    }

    private fun copyReport(report: String) {
        val clipboard = getSystemService(CLIPBOARD_SERVICE) as ClipboardManager
        clipboard.setPrimaryClip(ClipData.newPlainText("Rescue Vision live benchmark", report))
        Toast.makeText(this, "Benchmark results copied.", Toast.LENGTH_SHORT).show()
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
        updateControls()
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
                        setResult(RESULT_OK, Intent()
                            .putExtra(EXTRA_THRESHOLD, minimumConfidence / 100.0)
                            .putExtra(EXTRA_USE_YOLO, useYolo))
                        finish()
                    },
                    onFailure = { error ->
                        Log.w("RescueVision", "Could not prepare live frame", error)
                        savingFrame = false
                        updateControls()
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
                cancelBenchmark()
                benchmarkButton.isEnabled = false
                status.text = message
            }
        }
    }

    override fun onStop() {
        cancelBenchmark()
        super.onStop()
    }

    override fun onDestroy() {
        benchmarkHandler.removeCallbacks(countdownTask)
        benchmarkHandler.removeCallbacks(finishBenchmarkTask)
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
        private const val BENCHMARK_WARMUP_MS = 3_000L
        private const val BENCHMARK_DURATION_MS = 15_000L
        const val EXTRA_CAPTURE_PATH = "liveCapturePath"
        const val EXTRA_USE_YOLO = "useYolo"
        const val EXTRA_THRESHOLD = "liveThreshold"
    }
}

private data class LiveBenchmarkRun(
    val startEpochMs: Long,
    val width: Int?,
    val height: Int?,
    val fps: Double,
    val frames: Int,
    val median: Double,
    val p95: Double,
)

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
