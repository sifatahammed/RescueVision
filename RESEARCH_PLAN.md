# Rescue Vision Research Plan

**Status:** Proposed protocol. Dataset, model version, mobile runtime, test device, and results are pending verification. Record the final selections before running the held-out evaluation. See the [project README](README.md) for the prototype scope.

## Research questions

1. Does disaster-specific fine-tuning improve detection on ground-level disaster imagery compared with a lightweight general-purpose detector?
2. What offline inference latency and model size can the prototype achieve on a physical Android device?
3. How does detection performance change under controlled reductions in image quality?
4. How does the confidence threshold affect the trade-off between missed detections and false alarms?

## Data and model selection

- Prioritize ground-level imagery with usable bounding-box annotations or a documented, quality-checked conversion from compatible annotations. Candidate classes are people, vehicles, visibly damaged buildings, and rubble or debris. Define each retained class and its labeling rules before training. The custom model should include at least one disaster-specific class with enough examples for a meaningful preliminary evaluation.
- Record each source, dataset version, access date, license, attribution, annotation method, and restrictions on redistribution. Check permissions for images, annotations, pretrained weights, and exported weights separately. Publish only permitted artifacts. Where redistribution is restricted, provide source references and reproducible preparation steps where permitted.
- Deduplicate exact and near-duplicate images before splitting. Group images by disaster event or source sequence where identifiers are available. Keep each group within a single train, validation, or test split. Record the grouping method, seed, split manifest, class counts, image viewpoint, and any known overlap or gaps in coverage. If event-level separation is infeasible, document the alternative and limit generalization claims accordingly.
- Use training data to fit the model and validation data for model selection and threshold choice. Freeze the test manifest and evaluation settings before final scoring. If the dataset cannot support an independent comparison, report the constraint and describe the analysis as exploratory.
- Use a lightweight pretrained detector as the baseline and fine-tune from the same starting checkpoint where feasible. Document input resolution, preprocessing, training configuration, seed, environment, checkpoint selection, model hashes, and any architecture or label-map changes. Record exact versions for Python, PyTorch, export tooling, and the selected Android runtime.

## Experiment 1 — Disaster-specific fine-tuning

**Hypothesis.** Fine-tuning improves detection on disaster imagery for classes the baseline and custom model share.

Evaluate both checkpoints on the same held-out images with a documented class mapping, input resolution, and matching rules. Use one-to-one matching between predictions and ground-truth boxes of the same class. Report per-class support, precision, recall, mAP@0.50, mAP@0.50:0.95, and false-negative counts. State the operating confidence threshold and matching IoU used for precision, recall, and counts. Calculate AP from ranked detections with the evaluator's scoring configuration recorded. Use the mean over shared classes as the primary comparison, and report custom-only disaster classes separately. Report absolute scores and differences, including negative or inconclusive findings.

## Experiment 2 — Offline Android inference efficiency

**Hypothesis.** A lightweight model can complete image analysis on a physical Android device in airplane mode.

1. Verify the baseline offline on a camera or gallery image before starting custom training. Repeat the offline check for the exported custom model after installation. Record any failed runs and the conditions under which they occur.
2. Check export parity on a fixed image set by comparing classes, bounding boxes, and confidence scores against the desktop model. Document tolerances before evaluation and record deviations.
3. Benchmark each available model using the same fixed image set and comparable runtime settings. Start with 10 warm-up runs followed by at least 50 timed runs per configuration. Record any protocol changes and retain raw timings.
4. Report model file size, median and 95th-percentile inference latency, and median and 95th-percentile end-to-end latency. Define inference timing around the runtime call and end-to-end timing from image decoding through rendered detections. If live detection is implemented, report processed frames per second over a documented interval.

Log the phone model, Android version, APK build, runtime version, execution delegate, thread count, precision, input size, and factors such as thermal state that can affect repeatability. Treat findings as device-specific unless additional devices are tested.

## Experiment 3 — Environmental robustness

**Hypothesis.** Reduced visibility and image quality lower detection performance.

Use the original held-out images as the reference. Apply brightness reduction, blur, and simulated haze separately to the same images at predefined severity levels. Preserve geometry and bounding boxes. Save the transform code, parameters, and random seeds. Report performance by corruption and severity, including changes in mAP and recall and the number of additional missed detections. Use the same scoring settings across conditions and distinguish these synthetic tests from field evidence.

## Experiment 4 — Confidence threshold sensitivity

**Hypothesis.** Lower thresholds recover some missed detections and increase the number of false positives.

Define a threshold grid before evaluation, for example 0.10 to 0.90 in steps of 0.10. Keep the model, image set, non-maximum suppression settings, and matching IoU fixed within each sweep. Select any default research threshold on validation data using a stated criterion, such as maximum F1 on the shared classes. Freeze that choice before scoring the test set. Report test precision, recall, false positives, and false negatives across the predefined grid and at the selected threshold. Describe the threshold as a prototype setting for research and demonstration.

## Reproducibility and reporting

Publish the training notebook, environment and model configurations, dataset preparation and evaluation scripts, split documentation, benchmark logs, and a report with measured results and limitations. Record the code revision, artifact hashes, and deviations from this plan. Report sample and class counts alongside the metrics. Where enough independent events or sequences exist, estimate uncertainty using resampling at that group level. Otherwise, explain the small-sample limits on interpretation.

Protect sensitive photos and location metadata when preparing public artifacts. Treat model outputs as cues for human review. Damage detections describe visible image features and cannot establish structural safety. Operational deployment would require separate field validation.
