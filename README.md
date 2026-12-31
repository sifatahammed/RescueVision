# Rescue Vision

**Resource-efficient edge intelligence for disaster assessment in resource-constrained environments**

Rescue Vision is a noncommercial research project investigating whether lightweight computer vision can support visual assessment after disasters when internet connectivity and computing resources are limited. The Android prototype analyzes photos on the device so the assessment workflow can operate offline.

**Project status:** Research prototype in development. The bundled baseline detector supports offline photo analysis. A three-epoch TornadoNet CPU pilot completed a location-held-out evaluation. [Held-out results](RESEARCH_REPORT.md#held-out-damaged-building-evaluation).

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

## Optional YOLOv8n detector

Local research builds can include the pretrained YOLOv8n COCO detector alongside EfficientDet-Lite0. To prepare the optional assets, download the [YOLOv8n checkpoint used for this evaluation](https://github.com/ultralytics/assets/releases/download/v8.3.0/yolov8n.pt). In a Python environment with Ultralytics and ONNX installed, run the following from the repository root with `yolov8n.pt` available locally. See the [Ultralytics export guide](https://docs.ultralytics.com/modes/export/) and [model terms](https://www.ultralytics.com/license) before distributing a build containing the model.

```python
from pathlib import Path
from shutil import copyfile

from ultralytics import YOLO

model = YOLO("yolov8n.pt")
assert len(model.names) == 80 and model.names[0] == "person"
exported = model.export(
    format="onnx", imgsz=640, opset=17, simplify=False,
    dynamic=False, nms=False, device="cpu",
)
assets = Path("android/app/src/main/assets")
assets.mkdir(parents=True, exist_ok=True)
copyfile(exported, assets / "yolov8n.onnx")
(assets / "yolov8n-labels.txt").write_text(
    "\n".join(model.names[i] for i in range(80)) + "\n", encoding="utf-8",
)
```

Rebuild the APK to enable the **Detector** selector on **Home**, **Detect**, and **Lab**. The selection applies to camera and gallery photo analysis, live detection and frame review, Photo Diagnostics, and photo and live benchmarks. Saved assessments and exports record the model used. EfficientDet-Lite0 is selected by default. The optional weights are prepared locally.

## Optional damaged-building detector

Export each one-class YOLOv8n checkpoint to ONNX with a fixed 320 × 320 RGB input, opset 17, and embedded NMS disabled. The expected raw output shape is `[1, 5, 2100]`. Place each local export under `android/app/src/main/assets/` and rebuild the APK.

| Lab option | Local asset filename | Confidence | NMS IoU |
| --- | --- | ---: | ---: |
| Three-epoch pilot | `yolov8n-building-pilot.onnx` | 60% | 0.50 |
| 12-epoch pilot | `yolov8n-building-12-epoch.onnx` | 28% | 0.50 |

Open **Lab → Photo Diagnostics → Diagnostics model** and select one of the bundled models before choosing one or more photos. **Use main detector** uses the model selected at the top of the app. Prediction JSON records the confidence threshold and uses the label `visibly_damaged_building`.

Single-photo and batch diagnostics exports include the model display name and the following fields.

| Metadata | JSON field | CSV column |
| --- | --- | --- |
| Model ID | `modelId` | `model_id` |
| Model asset SHA-256 | `modelSha256` | `model_sha256` |
| Configured NMS IoU | `nmsIou` | `nms_iou` |

The building model IDs are `building` for the three-epoch pilot and `building-12` for the 12-epoch pilot. The SHA-256 identifies the exact bundled model file. EfficientDet-Lite0 leaves the CSV NMS IoU field blank and omits the JSON field.

The earlier one-epoch smoke-test checkpoint ran on Android and exported predictions for both sample photos. On the original negative photo, which had zero annotated damaged buildings, it returned 30 false alarms and reached the result cap. The [three-epoch Android check](RESEARCH_REPORT.md#three-epoch-android-test-build) matched all three annotated buildings in the original positive photo and returned one false alarm on the same original negative photo.

In a separate [PC evaluation of the three-epoch pilot checkpoint](RESEARCH_REPORT.md#held-out-damaged-building-evaluation), the model detected 45 of 107 annotated damaged buildings across 60 held-out photos at 60% confidence. Precision was 46.9% and recall was 42.1%. It returned seven false alarms across four of the nine photos with no annotated damage.

On the 40 Monette validation images, [suppression IoU 0.50](RESEARCH_REPORT.md#monette-suppression-validation) eliminated four duplicate detections and reduced total false alarms from 40 to 32, with one additional missed building. It is the validation candidate. The original held-out benchmark used 0.70.

In the [12-photo PC–Android comparison](RESEARCH_REPORT.md#12-photo-pcandroid-comparison), both runs detected the same 2 of 13 annotated damaged buildings and missed the other 11. Android reported eight false alarms and the PC reported nine. Both used 60% confidence and 0.50 NMS IoU.

A [PC source-resolution simulation](RESEARCH_REPORT.md#12-photo-source-resolution-simulation) on the same 12 originals found two correct detections at the original resolution and one at each tested long-edge cap (640, 320, and 160 px). The model input stayed at 320 × 320.

On Monette validation, the 12-epoch model at 28% confidence matched the 50.8% recall of the three-epoch pilot at 60% confidence. Total false alarms fell from 32 to 25, while false alarms on photos with no annotated damage rose from four to seven. Both used NMS IoU 0.50. [Monette training and confidence comparison](RESEARCH_REPORT.md#monette-training-and-confidence-comparison).

In a paired phone check on one held-out Dawson Springs photo, both Lab models missed the two annotated buildings. The three-epoch model returned two false alarms on the original photo. The 12-epoch model returned zero. [Paired phone check](RESEARCH_REPORT.md#two-model-android-phone-check).

In the 12-photo paired Android batch, the 12-epoch option at 28% confidence found four of 13 annotated damaged buildings on the originals. The three-epoch option at 60% confidence found two. Total false alarms fell from eight to seven, while false alarms on the four photos with no annotated damage rose from one to four. Across all 84 matched photo-condition pairs, median detector time was 222.4 ms for the three-epoch option and 208.3 ms for the 12-epoch option. Each model ran one batch at its own confidence threshold. [Paired Android batch results](RESEARCH_REPORT.md#paired-android-building-detector-batch).

### Automated Android check for both Lab models

Prepare both building model assets as described above. Copy the local TornadoNet photo `RV-HO-08-hartford.jpg` into `android/app/src/androidTest/assets/lab-building-fixture.jpg`. Its source path at dataset revision `856aa59f705fe01448e393fe5428bfae28d1858a` is `test/images/Hartford_87303_74085_vPoint_180781_centroid_87303_png.rf.2d86ff92a7a9caf99a98fca862201e8b.jpg`, with SHA-256 `bddcb51ff8bf71d6ece1fe72026af0089bdbd38ddf7fc521bff1308bd18f1ecf`. [TornadoNet dataset](https://huggingface.co/datasets/crumeike/tornadonet-datasets).

From the Android project directory, build the app and test APKs using Gradle, then install both on a USB-debugging-enabled device and run the instrumentation command.

```powershell
.\gradlew.bat --offline :app:assembleDebug :app:assembleDebugAndroidTest
adb install -r ../build/app/outputs/apk/debug/app-debug.apk
adb install -r ../build/app/outputs/apk/androidTest/debug/app-debug-androidTest.apk
adb shell am instrument -w com.example.rescue_vision.test/com.example.rescue_vision.LabDetectorInstrumentation
```

For a direct offline Gradle build, supply the local SDK root and installed NDK version via `-Pflutter.androidSdkRoot` and `-Pflutter.installedNdkVersions` if Flutter attempts native toolchain provisioning. A passing run prints `PASS: both Lab building models` with instrumentation result code `-1`.

The test runs both models through the native Photo Diagnostics path. It checks for at least one detection on the original fixture for each model and validates returned labels, confidence scores, normalized box coordinates, model IDs, SHA-256 fingerprints, and the configured 0.50 NMS IoU.

## Prototype features

- **Offline photo analysis** accepts camera or gallery photos and runs the selected detector on the device. Image Analysis shows bounding boxes, labels, and confidence scores. Adjust the minimum confidence, hide boxes to inspect the photo, and zoom in or reset the view.
- **Live detection** runs the selected detector on rear-camera frames with CameraX. Open **Detect → Start live camera** to see boxes, labels, and confidence scores. Use **Pause** to inspect a frame or adjust **Minimum confidence**. Tap **Analyze this frame** to run photo analysis on the displayed frame and carry the model selection and confidence threshold into Image Analysis. From there, add notes or GPS and save the result to History.
- **Assessment History** stores photos, detections, notes, and optional GPS coordinates with reported accuracy on the device. Refresh the list, sort by newest or oldest, and reopen or delete saved assessments. Export results as JSON or CSV. Coordinates are included only when **Include GPS in export** is enabled.
- **Live camera benchmark** runs from the live camera screen. Tap **Run benchmark** for a 3-second warm-up and a 15-second measurement. The countdown shows the current phase and measured frame count. **Cancel benchmark** stops the current run and keeps earlier results. Each completed run reports analyzed FPS, frame count, and median and 95th-percentile detector latency. Analysis is capped at 5 FPS. Use **Copy results** for the latest summary or **Save CSV** for per-frame timings and device details.
- **Across-run comparison** appears at the bottom of **Session runs** after at least two completed benchmarks in the same live-camera session. Each run lists its start time and analyzed frame size. The **Across runs** line shows the ranges of analyzed FPS, per-run median latency, and per-run p95 latency. Use **Copy session** or **Save CSV** in the session dialog to keep a report with one summary row per run. **Clear session** removes the runs from the screen. Previously exported files remain available.
- **Photo diagnostics** in **Lab** compares an original photo with mild and strong simulations of low light, blur, and haze. Switch between detection counts and changes from the original at 35%, 50%, 65%, 80%, and 95% confidence. Condition details at 35% show class counts, mean detection confidence, and a single detector-call latency measurement. Image details show the decoded-pixel SHA-256, dimensions, and device information. **Save diagnostics CSV** exports all 35 condition and threshold combinations with their settings and metrics. **Copy diagnostics summary** copies the counts and image fingerprint. **Export predictions JSON** saves the image fingerprint and the predicted labels, confidence scores, and normalized bounding boxes for all seven conditions. Use this export with reference annotations to evaluate localization, precision, and recall. Photo diagnostics requests up to 30 detections per condition across all labels. JSON and CSV exports record the configured limit. Precision and recall require labeled evaluation images.
- **Batch photo diagnostics** analyzes up to 20 selected photos on the device. In **Lab → Photo Diagnostics**, tap **Choose multiple photos**, select the files, and review the number analyzed and any failures. **Export batch predictions JSON** saves one named prediction record per successful photo and lists failed files separately. **Export batch diagnostics CSV** saves 35 data rows per successful photo, one per condition and threshold. Single-photo and batch exports include the source filename as `fileName` in JSON or `file_name` in CSV, along with the decoded-pixel fingerprint. Photo Diagnostics displays the latest completed single-photo or batch result with its export buttons. Canceling the picker keeps the previous result visible.
- **Research Lab** runs 10 warm-up passes and 50 timed detector calls on a selected photo. It reports median and 95th-percentile latency and the fastest-to-slowest range. Export individual timings to CSV or copy the summary to the clipboard. The measurement covers the detector call and excludes photo decoding and screen rendering.

**EfficientDet-Lite0 benchmark fix.** Closing a MediaPipe input recycles its bitmap. The photo benchmark now keeps that input open for all 10 warm-up and 50 timed calls. Live detection gives MediaPipe its own bitmap so the camera frame remains available for the preview.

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
| Image assessment | Flutter app for Android, camera capture and gallery import, labeled bounding boxes and confidence scores, and offline inference using a disaster-specific detector | Bundled, appropriately licensed demonstration images |
| Assessment records | Permission and inference failure handling, with clear research-use limitations | Local incident history with images, detections and notes, GPS coordinates with accuracy and source when available, and JSON and CSV export |
| Research tools | Baseline comparison, reproducible training notebook, dataset provenance and licensing, and a research report with GitHub documentation | Research Lab with model information and performance metrics, baseline and custom model selection, adjustable confidence threshold, repeatable device benchmarks, and robustness and threshold analysis |
| Release | Physical Android device testing, including airplane-mode inference, and an installable APK | Sustained live-camera performance measurements |

## Dataset and custom model training

### Dataset selection

The first experiment uses [TornadoNet](https://huggingface.co/datasets/crumeike/tornadonet-datasets), a collection of street-level post-tornado images with building bounding boxes. It was selected because it provides object-level annotations from the ground, which suit the Android photo workflow. The notebook maps damage states DS1–DS4 to one class, **visibly damaged building**, and retains images without damaged-building labels as potential negatives. Review the [published class map](https://huggingface.co/datasets/crumeike/tornadonet-datasets/blob/main/tornadonet.yaml) and the [dataset paper](https://arxiv.org/abs/2603.11557).

The dataset is released under **CC BY-NC-SA 4.0**. Keep the downloaded images outside Git and review the applicable terms before distributing images, checkpoints, or an APK containing a trained model. The imagery comes from one tornado outbreak and was captured with vehicle-mounted panoramic cameras. A location-held-out result measures transfer within that dataset. Performance on other hazards and ordinary phone imagery requires separate evaluation.

### Download and prepare the dataset in Colab

1. Open the [training notebook](research/Rescue_Vision_Colab.ipynb) in Google Colab. Run the package-install cell and the CPU build and smoke-test cell. These checks use synthetic input and do not download the training dataset or pretrained weights.
2. Run the dataset setup cell. It downloads the images and YOLO labels from `crumeike/tornadonet-datasets` through Hugging Face. Allow about 6 GB for the dataset, plus space for the environment and training outputs. The notebook records the resolved dataset revision in `dataset_revision.txt`.
3. Run the audit and review the displayed boxes, class counts, and inferred location groups. The notebook checks labels, removes exact duplicates and repeated source frames, then creates location-separated training, validation, and test sets. Keep `split_manifest.json` with the results so the same split can be reproduced.

### Train, evaluate, and save the custom model

1. Select a Colab GPU runtime. Keep `MODELS = ('yolov8n.pt',)` for the first run. Add `'yolov8s.pt'` to compare a larger model using the same split and training settings.
2. Set `RUN_TRAINING = True`. Rerun the settings cell as needed, then run the training cell. Fine-tuning starts from pretrained weights and saves the custom checkpoint as `/content/rescue_vision_results/<run-name>/weights/best.pt`.
3. Use validation results to select the checkpoint. Set `FINAL_CHECKPOINT` to its path and `RUN_FINAL_TEST = True`, then run the final evaluation cell. Keep the test split held out until model and threshold selection are complete.
4. Download the results folder before closing Colab. Keep the checkpoint, dataset revision, split manifest, run configuration, and measured results together.

The Android app currently runs EfficientDet-Lite0. The custom `best.pt` checkpoint needs a compatible mobile export and a prediction parity check before Android integration. Report damaged-building accuracy on the held-out dataset. Compare Android latency using the same device and input photos once a compatible export is available. A shared-class accuracy comparison requires a separately annotated evaluation set.

## Pilot results

The [Android baseline pilot report](RESEARCH_REPORT.md) documents three live-camera benchmark runs and a three-image person-detection pilot. The [six-image disaster-scene follow-up](RESEARCH_REPORT.md#six-image-disaster-scene-follow-up) reports person precision, recall, and false alarms on the original photos and their simulated variants. On the six originals, the baseline matched 7 of 17 annotated people at 35% confidence. In a paired 20-photo follow-up, increasing the diagnostics limit from 10 to 30 recovered one additional person on the original photos at 35% confidence. Recall increased from 53.3% to 54.4% with 10 false positives in both runs. The [person-detector comparison](RESEARCH_REPORT.md#person-detector-comparison) covers the desktop pilot and the paired Android evaluation. On the same phone at 35% confidence, YOLOv8n matched 58 of 90 annotated people on the original photos with six false positives. EfficientDet-Lite0 matched 49 with ten false positives. Median Photo Diagnostics detector time was 850 ms for YOLOv8n and 178 ms for EfficientDet-Lite0.

In the [three-run live-camera comparison](RESEARCH_REPORT.md#three-run-live-camera-follow-up), EfficientDet-Lite0 averaged 4.51 FPS (4.40–4.67) and YOLOv8n averaged 1.18 FPS (1.13–1.27) on the same Android phone. All three EfficientDet-Lite0 runs came first, followed by all three YOLOv8n runs. In a [separate reversed-order pair](RESEARCH_REPORT.md#reversed-order-live-camera-check), YOLOv8n ran first at 1.20 FPS and EfficientDet-Lite0 ran second at 4.40 FPS.

## Planned experiments

| Experiment | Design and measurements |
| --- | --- |
| Disaster-specific fine-tuning | Compare the pretrained baseline and fine-tuned detector on the same held-out images under equivalent settings. Report precision, recall, mAP@50, mAP@50–95, and false negatives for shared classes. Evaluate newly introduced classes separately. |
| Mobile inference efficiency | Run repeated tests after warm-up on a physical Android device and record its hardware and runtime configuration. Measure model size, median and 95th-percentile inference latency, end-to-end processing latency, and sustained live detection frame rate if available. Verify inference in airplane mode. |
| Environmental robustness | Apply reduced brightness, blur, and simulated haze at documented severity levels to the same held-out images. Compare performance with the original images. |
| Confidence threshold sensitivity | Sweep confidence thresholds and measure precision, recall, false positives, and false negatives. Use validation data to select thresholds and report final performance on held-out test data. |

## Roadmap

The Android baseline supports offline camera and gallery photo analysis, local assessments, and device benchmarking. The repository includes the Flutter app, research plan, and Colab notebook.

1. Fine-tune a custom detector on TornadoNet and evaluate it on held-out locations.
2. Export the selected checkpoint, check prediction parity, and compare on-device latency with the baseline.
3. Record repeated live-camera runs on Android and publish the methodology, measured results, and limitations.

## Responsible use and limitations

Rescue Vision is intended for research and demonstration. Treat detections as cues for human verification. Missed detections are possible, especially with poor visibility, occlusion, small objects, or imagery that differs from the training data. A bounding box around visible damage cannot establish structural safety. The planned synthetic robustness tests provide preliminary evidence about image degradation, while operational use would require field validation.

Assessments are stored on the device and can be deleted from History. Location is requested only when added to an assessment. Assessment exports contain detection data, settings, and notes. Include GPS coordinates only when the export calls for them.

## Future research

The Android prototype provides a basis for studying UAV-assisted assessment, adaptation between ground and aerial imagery, small-object detection, uncertainty-aware predictions, and distributed edge inference. Further work could study energy-aware inference, operation under intermittent connectivity, and how responders verify and use model outputs.

## Licensing and acknowledgments

Code licensing is to be confirmed against the repository's license. Datasets, pretrained weights, exported models, and demonstration images may carry separate terms. Their sources, licenses, attribution requirements, and redistribution permissions will be documented as artifacts are selected.
