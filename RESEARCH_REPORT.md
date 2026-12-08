# Rescue Vision | Android baseline pilot report

**Run date** — 8 December 2026, Asia/Dhaka

**Prototype** — Flutter Android app with the pretrained EfficientDet-Lite0 detector

**Device** — CPH2059, Android 11, CPU inference

## Scope

This pilot records live inference performance and person detection behavior on three evaluation images. The baseline detects general-purpose classes. Custom disaster-specific training and evaluation are outside the results reported here. See the [research plan](RESEARCH_PLAN.md) for the full experimental protocol.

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

## Follow-up evaluation

1. Assemble ground-level disaster images with recorded origins and permissions. Include scenes with multiple people, partially occluded or distant people, and scenes without people. Keep personal images and restricted material outside the public repository.
2. Label every visible person using a consistent box convention. Review a sample of annotations and freeze the source-image list and splits before looking at test predictions.
3. Generate the six variants from each original and reuse the reference boxes. Retain the JSON export and decoded-pixel fingerprint for each source image. Keep all variants of a source together.
4. For each threshold, match score-ranked boxes one-to-one at IoU ≥ 0.50. Count duplicate and unmatched predictions as false positives. Count unmatched references as misses. Report per-condition precision, recall, false positives, and misses with the number of independent source images. Use labeled negative images to check false alarms.
5. Report the official detector floor and cap with the metrics. Record the app revision, phone model, and benchmark settings. Repeat live runs across representative scenes and record the conditions. After custom training and mobile export, compare the custom and baseline latency on the same device and report custom damage-detection accuracy on its held-out split.

No representative disaster-scene predictions are included in this pilot. The original images and raw prediction exports are kept separately from this report.
