# Rescue Vision

**Resource-efficient edge intelligence for disaster assessment in resource-constrained environments**

Rescue Vision is a noncommercial research project investigating whether lightweight computer vision can support visual assessment after disasters when internet connectivity and computing resources are limited. The Android prototype analyzes photos on the device so the assessment workflow can operate offline.

**Project status:** Research prototype in development. The bundled baseline detector supports offline photo analysis. Custom model training, dataset selection, and formal evaluation are planned.

## Build and run the offline baseline

The Android prototype can analyze photos from the camera or gallery using Google's pretrained EfficientDet-Lite0 (int8) detector with MediaPipe Tasks Vision. The baseline detects general-purpose object classes. See [Google's Object Detector documentation](https://developers.google.com/edge/mediapipe/solutions/vision/object_detector#efficientdet-lite0-model-recommended) for model details. The model weights are downloaded separately and bundled into the APK at build time.

1. Install Flutter and the Android SDK. Run `flutter doctor -v` to identify missing Android tooling. In Android Studio's SDK Manager, install Android SDK Platform 36 and NDK (Side by side) `28.2.13676358` for the setup used to build this prototype.
2. From the cloned repository root, run the following in PowerShell to download the pinned model and check its SHA-256 hash.

   ```powershell
   $asset = 'android/app/src/main/assets/efficientdet_lite0.tflite'
   New-Item -ItemType Directory -Force -Path (Split-Path $asset) | Out-Null
   Invoke-WebRequest -Uri 'https://storage.googleapis.com/mediapipe-models/object_detector/efficientdet_lite0/int8/1/efficientdet_lite0.tflite' -OutFile $asset -ErrorAction Stop
   $expected = '0720BF247BD76E6594EA28FA9C6F7C5242BE774818997DBBEFFC4DA460C723BB'
   if ((Get-FileHash -LiteralPath $asset -Algorithm SHA256 -ErrorAction Stop).Hash -ne $expected) {
       throw 'Model checksum mismatch. Download the pinned model again before building.'
   }
   ```

3. Run `flutter pub get`, then `flutter build apk --debug`. The APK is written to `build/app/outputs/flutter-apk/app-debug.apk`.
4. Install the APK on an Android phone. Turn on airplane mode, turn off Wi-Fi, and use **Choose photo** with an image stored on the device. Check that Image Analysis opens and displays the expected detections for a clear example such as a photo of a person or a car.

The initial setup and build may need an internet connection. Photo inference runs locally with the bundled model. See [RESEARCH_PLAN.md](RESEARCH_PLAN.md) for the planned evaluation.

## Research question

Can disaster-specific fine-tuning improve a lightweight object detector on disaster imagery while keeping offline inference practical on affordable Android devices? The study also examines how image degradation and confidence thresholds affect missed detections and false alarms.

## Proposed architecture

```mermaid
flowchart LR
    A[Android camera or gallery] --> B[Image preprocessing]
    B --> C[On-device detector]
    D[Bundled model weights] --> C
    C --> E[Bounding boxes, labels, and confidence scores]
    E --> F[Local assessment history]
    G[Optional location and notes] --> F
    F --> H[JSON or CSV export]
    C --> I[Research Lab and device benchmarks]
```

The application will separate image capture, preprocessing, inference, local storage, and presentation. The planned stack is Flutter for Android and Python with PyTorch for training and evaluation, using a Google Colab GPU for fine-tuning. LiteRT and ONNX Runtime are candidate mobile runtimes. Training and model export occur outside the Android application.

## Planned prototype

| Area | Core deliverables | High-priority extensions |
| --- | --- | --- |
| Image assessment | Flutter app for Android, camera capture and gallery import, labeled bounding boxes and confidence scores, and offline inference using a disaster-specific detector | Live camera detection and bundled, appropriately licensed demonstration images |
| Assessment records | Permission and inference failure handling, with clear research-use limitations | Local incident history with images, detections and notes, GPS coordinates with accuracy and source when available, and JSON and CSV export |
| Research tools | Baseline comparison, reproducible training notebook, dataset provenance and licensing, and a research report with GitHub documentation | Research Lab with model information and performance metrics, baseline and custom model selection, adjustable confidence threshold, repeatable device benchmarks, and robustness and threshold analysis |
| Release | Physical Android device testing, including airplane-mode inference, and an installable APK | Sustained live-camera measurements if live detection is implemented |

## Model training and reproducibility

The study will start from a lightweight, general-purpose pretrained detector and fine-tune it on disaster imagery. A compact YOLO-family model is a candidate, subject to dataset compatibility, licensing, and export tests. Target classes are people, vehicles, visibly damaged buildings, and rubble or debris. Final coverage depends on the quality and availability of annotations. The custom detector will include at least one disaster-specific class with enough annotated examples for a preliminary evaluation.

The training notebook and supporting scripts will document dataset versions, sources, licenses, annotation definitions, preprocessing, split construction, configurations, dependencies, and training logs. Dataset selection will prioritize ground-level imagery and check for duplicate or near-duplicate images. Where possible, splits will separate disaster events or source sequences to reduce leakage. Model versions and hashes will identify the evaluated artifacts, and export tests will compare mobile predictions with the original model's outputs.

## Planned experiments

| Experiment | Design and measurements |
| --- | --- |
| Disaster-specific fine-tuning | Compare the pretrained baseline and fine-tuned detector on the same held-out images under equivalent settings. Report precision, recall, mAP@50, mAP@50–95, and false negatives for shared classes. Evaluate newly introduced classes separately. |
| Mobile inference efficiency | Run repeated tests after warm-up on a physical Android device and record its hardware and runtime configuration. Measure model size, median and 95th-percentile inference latency, end-to-end processing latency, and sustained live detection frame rate if available. Verify inference in airplane mode. |
| Environmental robustness | Apply reduced brightness, blur, and simulated haze at documented severity levels to the same held-out images. Compare performance with the original images. |
| Confidence threshold sensitivity | Sweep confidence thresholds and measure precision, recall, false positives, and false negatives. Use validation data to select thresholds and report final performance on held-out test data. |

## Roadmap and repository materials

1. Verify a baseline detector on a physical Android device and establish the offline camera and gallery workflow.
2. Select and document a dataset, fine-tune the custom detector, and verify its mobile export.
3. Run comparative evaluation and device benchmarks, then integrate the planned research and assessment tools.
4. Package the tested APK and document the methodology, measured results, and limitations.

The planned repository materials include the Flutter application, training notebook and dataset preparation scripts, benchmark and evaluation code, and research documentation. Release materials will include an APK and documentation for verified model artifacts as they become available.

## Responsible use and limitations

Rescue Vision is intended for research and demonstration. Treat detections as cues for human verification. Missed detections are possible, especially with poor visibility, occlusion, small objects, or imagery that differs from the training data. A bounding box around visible damage cannot establish structural safety. The planned synthetic robustness tests provide preliminary evidence about image degradation, while operational use would require field validation.

The proposed app will keep assessments on the device and allow users to delete them. Camera and location permissions will be handled explicitly, and users will control exports that may contain sensitive images or coordinates.

## Future research

The Android prototype provides a basis for studying UAV-assisted assessment, adaptation between ground and aerial imagery, small-object detection, uncertainty-aware predictions, and distributed edge inference. Further work could study energy-aware inference, operation under intermittent connectivity, and how responders verify and use model outputs.

## Licensing and acknowledgments

Code licensing is to be confirmed against the repository's license. Datasets, pretrained weights, exported models, and demonstration images may carry separate terms. Their sources, licenses, attribution requirements, and redistribution permissions will be documented as artifacts are selected.
