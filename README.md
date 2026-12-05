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
