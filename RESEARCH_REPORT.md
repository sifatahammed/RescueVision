# Rescue Vision | Android baseline pilot report

**Run date** — 8 December 2026, Asia/Dhaka

**Prototype** — Flutter Android app with the pretrained EfficientDet-Lite0 detector

**Device** — CPH2059, Android 11, CPU inference

## Scope

This report records live inference performance, a three-image person detection pilot, and a six-image disaster-scene follow-up. The baseline detects general-purpose classes. Custom disaster-specific training and evaluation are outside the results reported here. See the [research plan](RESEARCH_PLAN.md) for the full experimental protocol.

## Experiment 2 — Android inference efficiency

Three live-camera runs used 480 × 640 analyzed frames, a 3-second warm-up, a 15-second measurement window, and a 5 FPS analysis cap. Detector latency measures the model call. Analyzed FPS counts the frames completed during the live measurement window. Per-frame exports were used to recalculate the median and nearest-rank p95.

| Run | Analyzed frames | Analyzed FPS | Median detector latency | p95 detector latency |
| --- | ---: | ---: | ---: | ---: |
| 1 | 69 | 4.60 | 174.8 ms | 195.5 ms |
| 2 | 68 | 4.53 | 194.3 ms | 233.1 ms |
| 3 | 67 | 4.47 | 194.0 ms | 236.2 ms |

The prototype processed **204 frames in 45 measured seconds**, for **4.53 analyzed FPS** overall. Across runs, analyzed FPS varied by 0.13 and p95 latency varied by 40.7 ms. These values apply to one phone and the app's capped configuration. The exports do not record scene, lighting, or device temperature. Model-only latency and analyzed FPS do not establish end-to-end latency.

## Experiments 3 and 4 — Robustness and confidence thresholds

The three source images were a construction scene, a portrait, and a synthetic fantasy illustration. Each contained one annotated visible person. Each original was paired with six geometry-preserving simulations. Low-light variants multiplied RGB by 0.70 and 0.45. Blur variants downsampled by factors of 2 and 4 before upsampling. Haze variants overlaid RGB (220, 225, 230) with alpha values of 51/255 and 102/255.

The diagnostic CSVs and predictions JSONs were matched by their decoded-pixel SHA-256 fingerprints. Only `person` predictions entered scoring. Approximate manual reference boxes below were set before scoring and reused for every version of the same image. Coordinates are normalized in left, top, right, bottom order.

| Image | Reference box | Original person confidence | Original IoU |
| --- | --- | ---: | ---: |
| Construction scene | (0.55, 0.32, 0.82, 1.00) | 86.7% | 0.855 |
| Portrait | (0.00, 0.03, 1.00, 1.00) | 98.0% | 0.987 |
| Fantasy illustration | (0.00, 0.04, 0.89, 1.00) | 77.0% | 0.944 |

A retained prediction was matched when its intersection over union (IoU) with the reference box was at least 0.50. The detector exported predictions from a minimum confidence of 35%, with up to 10 results per condition. The table gives correct matches out of three annotated people per condition.

| Condition | 35% | 50% | 65% | 80% | 95% |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original | 3/3 | 3/3 | 3/3 | 2/3 | 1/3 |
| Mild low light | 3/3 | 3/3 | 3/3 | 3/3 | 1/3 |
| Strong low light | 3/3 | 3/3 | 3/3 | 2/3 | 1/3 |
| Mild blur | 3/3 | 3/3 | 3/3 | 3/3 | 1/3 |
| Strong blur | 3/3 | 3/3 | 3/3 | 3/3 | 1/3 |
| Mild haze | 3/3 | 3/3 | 3/3 | 3/3 | 1/3 |
| Strong haze | 3/3 | 3/3 | 3/3 | 3/3 | 1/3 |

All retained person predictions matched at every threshold. Observed precision was 100%, with zero false positives. At 80%, the original illustration and its strong low-light variant fell below the threshold. At 95%, only the portrait was detected. IoU ranged from **0.855 to 0.998** across the 21 paired cases at the 35% floor. The cases share three source images and are dependent. Confidence changes under simulation describe model behavior on these images.

## Six-image disaster-scene follow-up

This follow-up used six ground-level scenes from the Haiti and Aegean Sea earthquakes, Hurricane Harvey, and the Joplin tornado. Approximate manual boxes marked 17 visible people in four photos. Two photos contained no visible people. The original reference boxes were fixed before scoring and reused for all six simulated variants. The six exports used EfficientDet-Lite0 on the CPH2059 running Android 11, with a 35% detector floor and a cap of 10 returned detections per image.

Only `person` predictions entered scoring. Predictions were processed in descending confidence order and matched one-to-one to reference boxes at IoU ≥ 0.50. Unmatched predictions counted as false positives unless their center fell in a premarked ambiguous region. No predictions qualified for this exclusion. Unmatched reference boxes counted as missed people.

### Original photos

| Confidence threshold | Correct detections | False positives | Missed people | Precision | Recall |
| --- | ---: | ---: | ---: | ---: | ---: |
| 35% | 7 | 2 | 10 | 77.8% | 41.2% |
| 50% | 3 | 1 | 14 | 75.0% | 17.6% |
| 65% | 1 | 0 | 16 | 100% | 5.9% |
| 80% | 0 | 0 | 17 | — | 0% |
| 95% | 0 | 0 | 17 | — | 0% |

At 35%, the baseline missed 5 of 8 annotated people in the original night rescue scene and 3 of 6 in the original flood scene. One of the two original-photo false positives occurred on a photo with no visible people.

### Environmental robustness at 35% confidence

| Condition | Correct detections | False positives | Missed people |
| --- | ---: | ---: | ---: |
| Original | 7 | 2 | 10 |
| Mild low light | 6 | 2 | 11 |
| Strong low light | 6 | 3 | 11 |
| Mild blur | 6 | 2 | 11 |
| Strong blur | 7 | 0 | 10 |
| Mild haze | 7 | 2 | 10 |
| Strong haze | 6 | 1 | 11 |

The simulations shifted false positives and matched detections in this sample. The strong-blur result is an observation from these six photos. It does not establish that blur improves detection.

### Threshold sensitivity across paired conditions

The original and six variants yield 42 image-condition pairs and 119 reference instances. Those instances are repeated observations of 17 annotated people across six source photos.

| Confidence threshold | Correct detections | False positives | Missed people | Precision | Recall |
| --- | ---: | ---: | ---: | ---: | ---: |
| 35% | 45 | 12 | 74 | 78.9% | 37.8% |
| 50% | 22 | 3 | 97 | 88.0% | 18.5% |
| 65% | 4 | 0 | 115 | 100% | 3.4% |
| 80% | 0 | 0 | 119 | — | 0% |
| 95% | 0 | 0 | 119 | — | 0% |

The two no-person photos and their variants produced six false alarms at 35% and none at 50% or higher. Higher thresholds removed false alarms and sharply reduced recall. Precision is undefined when no predictions are retained. These results are descriptive. Use a larger labeled set before selecting a default confidence threshold.

## Person detector comparison

The reviewed evaluation set contains 20 disaster-scene photos and 90 reference people. Predicted person boxes are matched one to one at IoU ≥ 0.50 in descending confidence order. An unmatched prediction centered in an annotated ignore region is excluded. These results are descriptive for this set.

### EfficientDet-Lite0 detection limit

The paired Android runs used the same decoded image fingerprints, seven conditions, and five thresholds on device CPH2059 (Android 11). Increasing the result limit from 10 to 30 changed only the original D19 photo at 35% confidence. One new prediction matched an annotated person and another fell in an ignore region. Across the 20 originals, correct detections rose from 48 to 49, recall rose from 53.3% to 54.4%, and false positives remained at 10.

### Pretrained YOLOv8n on the 20 original photos

YOLOv8n used COCO pretrained weights on the Windows CPU. EfficientDet-Lite0 used the 30-result Android export. Both models used the same reviewed person annotations and matching rule.

| Model at 35% confidence | Correct detections | False positives | Missed people | Precision | Recall |
| --- | ---: | ---: | ---: | ---: | ---: |
| EfficientDet-Lite0 | 49 | 10 | 41 | 83.1% | 54.4% |
| YOLOv8n | 56 | 6 | 34 | 90.3% | 62.2% |

### Paired Android check on D19

The two Android exports used the same photo fingerprint, device, and 30-result limit. At 35% on the original image, EfficientDet-Lite0 matched 9 of 14 people with one false positive. YOLOv8n matched 7 with zero false positives. At 50%, both matched four people. At 35% under strong haze, YOLOv8n matched eight and EfficientDet-Lite0 matched six.

### Paired Android evaluation on 20 photos

Both detectors analyzed the same 20 photos on a CPH2059 running Android 11, with a 30-result limit across classes per condition. The decoded image fingerprints and condition settings matched. Each model's JSON and CSV agreed on counts and labels across 700 rows covering seven conditions and five thresholds. Both batches completed with zero failed photos.

| Original photos at 35% confidence | Correct detections | False positives | Missed people | Precision | Recall | Median detector time | p95 detector time |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| EfficientDet-Lite0 | 49 | 10 | 41 | 83.1% | 54.4% | 177.6 ms | 226.8 ms |
| YOLOv8n (COCO) | 58 | 6 | 32 | 90.6% | 64.4% | 850.5 ms | 903.2 ms |

| Condition at 35% confidence | EfficientDet correct / false positives | YOLOv8n correct / false positives |
| --- | ---: | ---: |
| Original | 49 / 10 | 58 / 6 |
| Mild low light | 40 / 12 | 58 / 6 |
| Strong low light | 42 / 9 | 57 / 5 |
| Mild blur | 42 / 11 | 60 / 3 |
| Strong blur | 38 / 7 | 49 / 4 |
| Mild haze | 47 / 9 | 59 / 7 |
| Strong haze | 42 / 9 | 58 / 3 |

YOLOv8n matched more people and generated fewer false positives in all seven conditions at 35%. Strong blur gave the lowest recall for both models, at 42.2% for EfficientDet-Lite0 and 54.4% for YOLOv8n. On the original images at 50%, YOLOv8n matched 51 people with one false positive, and EfficientDet-Lite0 matched 30 with three false positives.

The original-photo timing summary uses one detector-call sample per photo, with p95 calculated by nearest rank. The five threshold rows for a photo and condition repeat the same timing sample. These timings describe the Photo Diagnostics path on this phone. Live camera frame rate and repeated benchmark latency are separate measurements. The Colab experiment evaluates custom damaged-building detection on a location-held-out building dataset.

## Live camera benchmark comparison

Each detector completed one live-camera benchmark on the CPH2059 running Android 11. Both exports report CPU execution, 480 × 640 analyzed frames, a 3-second warm-up, a 15-second measurement window, and a 5 FPS analysis cap. The YOLOv8n run was recorded on December 9, 2026, and the EfficientDet-Lite0 run on December 10, 2026 (Dhaka time).

| Detector | Analyzed frames | Analyzed FPS | Median detector time | p95 detector time |
| --- | ---: | ---: | ---: | ---: |
| EfficientDet-Lite0 | 69 | 4.6 | 177.3 ms | 207.8 ms |
| YOLOv8n (COCO) | 12 | 0.8 | 1,085.2 ms | 1,155.9 ms |

Frame counts, FPS, medians, and nearest-rank p95 values were recalculated from the per-frame CSV rows and agreed with the app summaries. EfficientDet-Lite0 processed 5.75 times as many frames per second in these runs. The exports do not establish matching scenes, phone temperatures, or app build revisions. Treat this result as an initial same-device comparison. Repeat both models in alternating order on the same scene and app build to estimate run-to-run variation.

### Three-run live camera follow-up

On December 11, 2026 (Dhaka time), each detector completed three runs on the same CPH2059 (Android 11). All six exports reported CPU execution, 480 × 640 analyzed frames, a 3-second warm-up, a 15-second measurement, and a 5 FPS cap. Frame counts, FPS, medians, and nearest-rank p95 values were checked against the per-frame CSV rows.

| Detector | Run | Frames analyzed | FPS | Median detector time | p95 detector time |
| --- | ---: | ---: | ---: | ---: | ---: |
| EfficientDet-Lite0 | 1 | 66 | 4.40 | 199.2 ms | 234.9 ms |
| EfficientDet-Lite0 | 2 | 70 | 4.67 | 182.5 ms | 198.0 ms |
| EfficientDet-Lite0 | 3 | 67 | 4.47 | 177.8 ms | 215.6 ms |
| YOLOv8n (COCO) | 1 | 19 | 1.27 | 742.1 ms | 793.3 ms |
| YOLOv8n (COCO) | 2 | 17 | 1.13 | 830.4 ms | 844.0 ms |
| YOLOv8n (COCO) | 3 | 17 | 1.13 | 826.5 ms | 847.5 ms |

EfficientDet-Lite0 analyzed 203 frames across its three runs (4.51 FPS), and YOLOv8n analyzed 53 (1.18 FPS). EfficientDet-Lite0 had 3.83 times the observed throughput. The timestamps show that the runs were grouped by model. All three EfficientDet-Lite0 runs came first, followed by all three YOLOv8n runs. Because model and test order varied together, the comparison cannot isolate any order or phone-temperature effects.

### Reversed-order live camera check

On December 12, 2026 (Dhaka time), YOLOv8n ran first and EfficientDet-Lite0 ran second, approximately 46.5 seconds apart by measurement start time. Both exports reported the same CPH2059 (Android 11), CPU execution, 480 × 640 analyzed frames, a 3-second warm-up, a 15-second measurement window, and a 5 FPS cap. Frame counts, rates, medians, and nearest-rank p95 values were verified from the per-frame CSV rows.

| Run order | Detector | Frames analyzed | FPS | Median detector time | p95 detector time |
| --- | --- | ---: | ---: | ---: | ---: |
| First | YOLOv8n (COCO) | 18 | 1.20 | 758.7 ms | 838.8 ms |
| Second | EfficientDet-Lite0 | 66 | 4.40 | 202.5 ms | 238.8 ms |

EfficientDet-Lite0 processed 3.67 times as many frames per second in this pair, close to the 3.83 times observed in the earlier grouped runs. The gap persisted with YOLOv8n running first. One reversed-order pair leaves the size of any order or temperature effect uncertain. These runs are reported separately from the six-run comparison.

## Local damaged-building detector smoke test

A 12-image TornadoNet sample was downloaded as individual JPEGs and labels. The one-class conversion preserved the coordinates of 26 damage boxes, remapped their class to zero, and removed seven undamaged-building annotations. Two images had empty labels after conversion. The location-grouped smoke split used six training images, four validation images, and two reserved test images.

YOLOv8n completed one CPU epoch at 320 × 320 using the local pretrained checkpoint. Validation completed and the checkpoint reloaded with the single `visibly_damaged_building` label. This run tested the pipeline. Estimating accuracy requires a larger, independently evaluated set.

The same checkpoint was exported to fixed-shape ONNX at opset 17. On all 12 sample images, PyTorch and ONNX Runtime agreed on class IDs and detection counts under matched settings. The maximum raw confidence difference was approximately 0.000011, and the maximum final box-coordinate difference was 0.005 pixels. Both runtimes reached the 30-result limit on every image in the parity check.

The Android APK built successfully and its bundled model matched the local ONNX export by SHA-256. Widget tests covered single-photo and batch routing to the optional Lab detector. Two batch exports from the CPH2059 each processed the same two test photos across seven conditions with zero reported failures. Both identified the model as the YOLOv8n damaged-building smoke-test checkpoint and used only the label `visibly_damaged_building`.

| Original test photo | Annotated damaged buildings | Returned boxes per export |
| --- | ---: | ---: |
| `TN01-test-leachville.jpg` | 2 | 30 |
| `TN02-test-leachville.jpg` | 0 | 30 |

Both originals reached the configured 30-result cap in each export. The 30 boxes on the negative image were false alarms relative to the annotations. The positive image count gives no true-positive count without box matching. This verifies the Android inference and export path. The separate held-out evaluation below uses the three-epoch pilot checkpoint.

## Held-out damaged-building evaluation

YOLOv8n was fine-tuned for three CPU epochs at 320 × 320 on 120 TornadoNet images from five training locations. The 40 Monette validation images were used to select the checkpoint and the 60% confidence threshold. Threshold selection maximized F1 across 19 validation thresholds from 5% to 95%. The checkpoint and split fingerprints were checked before the test. The test used 60 reserved images from Dawson Springs and Hartford, with both locations excluded from training and validation.

Scoring matched predictions to reference boxes one to one in descending confidence order at IoU ≥ 0.50. Inference used NMS IoU 0.70 and a maximum of 30 detections per image. The frozen model ran on the PC without further training.

| Held-out location | Images | Reference boxes | Correct detections | False alarms | Missed buildings | Precision | Recall | F1 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Dawson Springs | 40 | 80 | 33 | 33 | 47 | 50.0% | 41.3% | 45.2% |
| Hartford | 20 | 27 | 12 | 18 | 15 | 40.0% | 44.4% | 42.1% |
| **Total** | **60** | **107** | **45** | **51** | **62** | **46.9%** | **42.1%** | **44.3%** |

Among the nine images with no annotated damage, four were flagged and accounted for seven of the 51 false alarms. Dawson Springs accounted for five false alarms on three of five negative images. Hartford accounted for two false alarms on one of four negative images.

These pilot results apply to two held-out locations from TornadoNet. The evaluation used the three-epoch checkpoint on the PC. The earlier Android smoke test used a different, one-epoch checkpoint. A comparison against a detector with compatible building labels is still needed to measure the benefit of fine-tuning.

## Monette suppression validation

The frozen pilot checkpoint was evaluated on the 40 Monette validation images (65 reference boxes). The confidence threshold stayed at 60%, reference matching IoU at 0.50, and the result cap at 30. Only the non-maximum suppression (NMS) IoU varied. A lower NMS IoU suppresses overlapping predictions more aggressively. A duplicate is an unmatched prediction with IoU of at least 0.50 against an already matched reference.

| NMS IoU | Correct detections | Duplicate boxes | Total false alarms | Missed buildings | F1 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 0.70 (original) | 34 | 4 | 40 | 31 | 48.9% |
| 0.60 | 33 | 0 | 35 | 32 | 49.6% |
| **0.50 (validation candidate)** | **33** | **0** | **32** | **32** | **50.8%** |
| 0.40 | 30 | 0 | 30 | 35 | 48.0% |
| 0.30 | 30 | 0 | 30 | 35 | 48.0% |

NMS IoU 0.50 gave the highest validation F1 in this sweep. It removed eight false alarms and lost one correct detection compared with 0.70. Every setting produced four false alarms across four of the six images with no annotated damage. The 0.50 setting is a validation candidate. The held-out benchmark above remains the original evaluation at NMS IoU 0.70.

## Three-epoch Android test build

The frozen three-epoch YOLOv8n building checkpoint was exported locally to ONNX at 320 × 320 with opset 17 and embedded NMS disabled. The optional **Lab → Photo Diagnostics** detector uses a fixed 60% confidence threshold, 0.50 NMS IoU, and a 30-result cap. Prediction JSON records the model name, confidence threshold, and NMS IoU. The APK build passed Flutter analysis and all five widget tests, and the packaged model matched the local ONNX export by SHA-256.

Phone exports from the CPH2059 running Android 11 confirmed the three-epoch model, 60% confidence, and 0.50 NMS IoU. Both photos completed all seven diagnostic conditions.

| Original phone test photo | Reference buildings | Correct detections | False alarms | Misses |
| --- | ---: | ---: | ---: | ---: |
| `TN05-val-mayfield.jpg` | 3 | 3 | 0 | 0 |
| `TN02-test-leachville.jpg` | 0 | 0 | 1 | 0 |

Predictions were matched one to one at IoU ≥ 0.50. The positive photo was part of the three-epoch pilot training split despite its test-pack filename. Strong blur on that photo yielded two correct detections, two false alarms, and one miss. On the negative photo, the original, mild low light, mild blur, and strong blur each yielded one false alarm. Strong low light and both haze conditions yielded zero.

The negative photo's decoded image fingerprint matched the earlier Android smoke test, which returned 30 false alarms on the original and reached its cap. The checkpoint, confidence threshold, and suppression setting changed together, so the two builds cannot isolate the effect of each change. These phone checks verify deployment. The 60-photo PC evaluation remains the held-out benchmark.

The app setting uses the Monette validation candidate. The Dawson Springs and Hartford benchmark above remains the frozen evaluation at 0.70 NMS IoU. The new Android build has no held-out result at 0.50.

## 12-photo PC–Android comparison

The paired check used 12 original photos selected from the 60-photo held-out set, six each from Dawson Springs and Hartford. Each location contributed four photos with annotated damage and two with no annotated damage. Both runs used the three-epoch ONNX model at 320 × 320, 60% confidence, 0.50 NMS IoU, and a 30-result cap. Predictions were matched to references one to one at IoU ≥ 0.50.

| Runtime | Reference buildings | Correct detections | False alarms | Misses | Precision | Recall |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Android Photo Diagnostics | 13 | 2 | 8 | 11 | 20.0% | 15.4% |
| PC ONNX Runtime | 13 | 2 | 9 | 11 | 18.2% | 15.4% |

Every Android box had a PC counterpart with IoU of at least 0.86. The match count was ten. The runtimes found the same two reference buildings and missed the same eleven. The PC returned one additional false alarm on RV-HO-01 at 60.14% confidence. Both flagged one of the four photos with no annotated damage.

The paired check shows that the misses reproduced across the two implementations on this subset. The original 60-photo PC benchmark above used 0.70 NMS IoU and retains its original results.

## 12-photo source-resolution simulation

The same 12 original photos from Dawson Springs and Hartford were rerun on the PC with the three-epoch ONNX model. Each resized variant preserved aspect ratio and used area interpolation to cap the source image’s long edge before model preprocessing. The model input stayed at 320 × 320, with 60% confidence, 0.50 NMS IoU, a 30-result cap, and one-to-one reference matching at IoU ≥ 0.50. The original-resolution run reproduced the earlier PC counts on all 12 photos.

| Source photo long-edge cap | Correct detections | False alarms | Missed buildings |
| --- | ---: | ---: | ---: |
| Original resolution | 2 | 9 | 11 |
| 640 px | 1 | 6 | 12 |
| 320 px | 1 | 6 | 12 |
| 160 px | 1 | 4 | 12 |

Every downsampled setting produced one fewer correct detection across the 13 reference buildings. Each setting, including the original, produced one false alarm on the four negative photos. This PC simulation changed the resolution of existing files before inference. Measuring the effect of Android camera capture would require a separate capture experiment. The original 60-photo held-out benchmark at 0.70 NMS IoU remains unchanged.

## Monette training and confidence comparison

Both YOLOv8n runs used the same 120 local training images and pretrained starting weights, with CPU training at 320 × 320, batch size four, and seed 42. Extending training changed the epoch-dependent learning-rate and augmentation schedules. The 12-epoch run took about six minutes, including setup and validation.

Both checkpoints were evaluated on 40 Monette images containing 65 reference boxes. Scoring used 320 × 320 input, NMS IoU 0.50, a 30-result cap, and one-to-one matching at IoU ≥ 0.50. The 12-epoch confidence sweep covered 5% to 95% in one-percentage-point increments.

| Model and confidence | Correct detections | False alarms | Misses | Recall | Precision | F1 | False alarms on negative images |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Three epochs, 60% | 33 | 32 | 32 | 50.8% | 50.8% | 50.8% | 4 |
| 12 epochs, 60% | 19 | 8 | 46 | 29.2% | 70.4% | 41.3% | 2 |
| 12 epochs, 28% | 33 | 25 | 32 | 50.8% | 56.9% | 53.7% | 7 |
| 12 epochs, 23% | 35 | 31 | 30 | 53.8% | 53.0% | 53.4% | 7 |
| 12 epochs, 20% | 38 | 36 | 27 | 58.5% | 51.4% | 54.7% | 7 |

At 60%, the longer run reduced false alarms by 24 and missed 14 additional buildings. At 28%, it matched baseline recall with seven fewer false alarms overall. At 23%, it achieved the highest recall among settings with at most 32 total false alarms. The highest F1 occurred at 20%. Each of the three lower thresholds flagged four of six negative images, as did the baseline. The lower thresholds produced seven false alarms across those images compared with four for the baseline.

These operating points were selected on Monette validation data. The separate 60-photo evaluation reports the original three-epoch checkpoint at 60% confidence and NMS IoU 0.70.

## Two-model Android phone check

The shared model configuration supplies the asset filename, input size, confidence threshold, and NMS IoU to the Android detector and Lab selector. Prediction exports identify the selected model and record its confidence threshold and NMS IoU. The offline debug APK contained both checked ONNX assets. Flutter analysis and all five widget tests passed, including single-photo and batch routing for both building options.

Both phone exports came from the same CPH2059 and used the same decoded fingerprint for `RV-HO-04-dawsonsprings.jpg`, a held-out photo with two annotated damaged buildings. The original and all six simulated conditions were exported. Scoring used one-to-one reference matching at IoU ≥ 0.50.

| Model and confidence | NMS IoU | Correct detections on original | False alarms on original | Missed buildings on original |
| --- | ---: | ---: | ---: | ---: |
| Three epochs, 60% | 0.50 | 0 | 2 | 2 |
| 12 epochs, 28% | 0.50 | 0 | 0 | 2 |

The three-epoch model also returned one false alarm under mild low light. The 12-epoch model returned zero boxes across all seven conditions. This single-photo deployment check uses different confidence thresholds for the two checkpoints. A paired batch is needed to estimate their recall and false-alarm trade-off on Android.

## Paired Android building-detector batch

Both Lab models analyzed the same 12 held-out photos from Dawson Springs and Hartford on a CPH2059 running Android 11. The decoded image fingerprints and all seven photo-condition settings matched between exports. The set contained 13 annotated damaged buildings and four photos with no annotated damage. Both models used NMS IoU 0.50 and a 30-result cap. Scoring matched predictions to reference boxes one to one at IoU ≥ 0.50.

| Model on original photos | Correct detections | False alarms | Misses | Precision | Recall | False alarms on negative photos | Negative photos flagged |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Three epochs, 60% confidence | 2 | 8 | 11 | 20.0% | 15.4% | 1 | 1 of 4 |
| 12 epochs, 28% confidence | 4 | 7 | 9 | 36.4% | 30.8% | 4 | 3 of 4 |

| Image condition | Three-epoch correct / false alarms | 12-epoch correct / false alarms |
| --- | ---: | ---: |
| Original | 2 / 8 | 4 / 7 |
| Mild low light | 1 / 8 | 2 / 5 |
| Strong low light | 0 / 7 | 2 / 5 |
| Mild blur | 2 / 5 | 4 / 6 |
| Strong blur | 1 / 6 | 4 / 5 |
| Mild haze | 1 / 4 | 4 / 4 |
| Strong haze | 1 / 2 | 2 / 3 |

The 12-epoch option found more reference buildings in every condition. On the originals, it produced one fewer total false alarm and three more false alarms on negative photos. This comparison measures two configured Lab options on a selected subset. It includes both a checkpoint change and a confidence change.

### Paired Android detector times

Both diagnostics CSVs matched their prediction JSONs and were paired by filename and condition. Phone, decoded image fingerprints, image dimensions, and condition settings agreed. The Android app recorded one detector time per photo and condition. The p95 values use the nearest-rank calculation.

| Detector timing | Pairs | Three-epoch median | Three-epoch p95 | 12-epoch median | 12-epoch p95 |
| --- | ---: | ---: | ---: | ---: | ---: |
| All seven conditions | 84 | 222.4 ms | 236.4 ms | 208.3 ms | 225.2 ms |
| Original photos | 12 | 227.7 ms | 245.7 ms | 217.4 ms | 246.6 ms |

The 12-epoch option was faster in 65 of 84 matched pairs. The median paired difference was 12.4 ms in its favor. On the originals it was faster in six of 12 pairs, with a median paired difference of 5.1 ms in its favor. The original-photo p95 values were within 0.9 ms.

Each model ran one batch at a different confidence threshold. The three-epoch threshold was 60% and the 12-epoch threshold was 28%. Both used NMS IoU 0.50. The results describe the two Lab configurations as run. Repeated batches at matched confidence would be needed to isolate the checkpoint effect on latency.

## Diagnostics export provenance

The Android build records the detector configuration ID and SHA-256 of the bundled model asset for single-photo and batch diagnostics. Prediction JSON includes `modelId` and `modelSha256`. The diagnostics CSV appends `nms_iou`, `model_id`, and `model_sha256` to each row. The NMS IoU field reports the app configuration for ONNX detectors. EfficientDet-Lite0 leaves the CSV field blank and omits NMS IoU in JSON because the app configures no NMS IoU for that detector.

Flutter analysis and all five widget tests passed, including checks for the serialized metadata. The debug APK built offline. On a CPH2059 running Android 11, the JSON and all seven CSV rows for `RV-HO-07-hartford.jpg` agreed on model ID `building-12`, 28% confidence, and 0.50 NMS IoU. Both exports reported SHA-256 `348646249ebe81d876a6f3e37785f1ea435eb5e439457cb871102933e3cd8c6d`, which matched the 12-epoch ONNX asset packaged in the test APK. The benchmark sections above report the settings and fields available in the original exports.

### Native Android detector test

An instrumentation test runs both bundled Lab models on the same local Hartford fixture through the native Photo Diagnostics path. For each model it verifies seven conditions, at least one detection on the original, valid normalized boxes and labels, the confidence threshold, model ID, SHA-256 of the bundled asset, and NMS IoU 0.50. These checks cover Android integration and metadata. Detection accuracy is measured separately against reference annotations.

The debug app and instrumentation APKs built offline. The test APK contained the fixture and declared the runner for the Rescue Vision app. On-device execution is pending. The installed emulator could not boot because hardware acceleration was unavailable.

## Follow-up evaluation

1. Assemble ground-level disaster images with recorded origins and permissions. Include scenes with multiple people, partially occluded or distant people, and scenes without people. Keep personal images and restricted material outside the public repository.
2. Label every visible person using a consistent box convention. Review a sample of annotations and freeze the source-image list and splits before looking at test predictions.
3. Generate the six variants from each original and reuse the reference boxes. Retain the JSON export and decoded-pixel fingerprint for each source image. Keep all variants of a source together.
4. For each threshold, match score-ranked boxes one-to-one at IoU ≥ 0.50. Count duplicate and unmatched predictions as false positives. Count unmatched references as misses. Report per-condition precision, recall, false positives, and misses with the number of independent source images. Use labeled negative images to check false alarms.
5. Report the official detector floor and cap with the metrics. Record the app revision, phone model, and benchmark settings. Repeat live runs across representative scenes and record the conditions. After custom training and mobile export, compare the custom and baseline latency on the same device and report custom damage-detection accuracy on its held-out split.

The original images, manual annotations, and raw prediction exports are kept separately from this report.
