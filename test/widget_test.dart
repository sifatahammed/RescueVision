import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rescue_vision/main.dart';

void main() {
  testWidgets('Selected detector is passed to all detection actions', (
    tester,
  ) async {
    const channel = MethodChannel('rescue_vision/detector');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <String>[];
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'photoDiagnosticsHasYolo') return true;
      if (call.method == 'photoDiagnosticsBuildingModels') {
        return [
          {
            'id': 'building',
            'name': 'Three-epoch pilot',
            'confidencePercent': 60,
            'nmsIou': 0.5,
          },
          {
            'id': 'building-12',
            'name': '12-epoch pilot',
            'confidencePercent': 28,
            'nmsIou': 0.5,
          },
        ];
      }
      final model = (call.arguments as Map)['model'];
      calls.add('${call.method}:$model');
      return null;
    });

    Future<void> tap(String label) async {
      final finder = find.text(label);
      if (finder.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          finder,
          150,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(const RescueVisionApp());
    await tester.pumpAndSettle();
    await tap('Detector · EfficientDet-Lite0');
    await tap('Detector · YOLOv8n (COCO)');
    await tap('Choose photo');
    await tap('Take photo');
    await tap('Detect');
    await tap('Start live camera');
    await tap('Lab');
    await tap('Choose photo and run');
    await tap('Choose photo for diagnostics');
    await tap('Choose multiple photos');
    await tap('Use main detector');
    await tap('Three-epoch pilot · 60% confidence · 0.50 NMS IoU');
    await tap('Choose photo for diagnostics');
    await tap('Choose multiple photos');
    await tap('Three-epoch pilot · 60% confidence · 0.50 NMS IoU');
    await tap('12-epoch pilot · 28% confidence · 0.50 NMS IoU');
    await tap('Choose photo for diagnostics');
    await tap('Choose multiple photos');
    expect(calls, [
      'pickAndAnalyze:yolov8n',
      'captureAndAnalyze:yolov8n',
      'openLiveDetection:yolov8n',
      'benchmarkPhoto:yolov8n',
      'diagnosticPhoto:yolov8n',
      'diagnosticsBatch:yolov8n',
      'diagnosticPhoto:building',
      'diagnosticsBatch:building',
      'diagnosticPhoto:building-12',
      'diagnosticsBatch:building-12',
    ]);
  });

  testWidgets('Home offers offline photo analysis', (tester) async {
    await tester.pumpWidget(const RescueVisionApp());
    expect(find.text('Rescue Vision'), findsOneWidget);
    expect(find.text('Choose photo'), findsOneWidget);
  });

  testWidgets('Saving an assessment persists the entered note', (tester) async {
    final folder = Directory.systemTemp.createTempSync('rescue-assessment-');
    addTearDown(() {
      for (final entry in folder.listSync().whereType<File>()) {
        entry.deleteSync();
      }
      folder.deleteSync();
    });
    const channel = MethodChannel('rescue_vision/detector');
    final messenger = tester.binding.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'pickAndAnalyze':
          return {
            'image': base64Decode(
              'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
            ),
            'width': 1,
            'height': 1,
            'detections': [],
          };
        case 'assessmentDirectory':
          return folder.path;
        default:
          throw MissingPluginException(call.method);
      }
    });

    await tester.pumpWidget(const RescueVisionApp());
    await tester.tap(find.text('Choose photo'));
    await tester.pumpAndSettle();
    expect(find.text('Image Analysis'), findsOneWidget);
    final zoom = find.text('Zoom photo');
    await tester.scrollUntilVisible(zoom, 200);
    await tester.ensureVisible(zoom);
    await tester.pumpAndSettle();
    await tester.tap(zoom);
    await tester.pumpAndSettle();
    expect(find.text('Photo preview'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    final notes = find.byType(TextField);
    final page = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(notes, 250, scrollable: page);
    await tester.enterText(notes, 'Cracked wall near the entrance');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    final save = find.text('Save assessment');
    await tester.scrollUntilVisible(save, 200, scrollable: page);
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();

    final saved = await tester.runAsync(() async {
      await tester.tap(save);
      for (var attempt = 0; attempt < 100; attempt++) {
        final records = folder
            .listSync()
            .whereType<File>()
            .where((file) => file.path.endsWith('.json'))
            .toList();
        await tester.pump();
        if (records.isNotEmpty &&
            find.text('Assessment saved').evaluate().isNotEmpty) {
          return jsonDecode(records.single.readAsStringSync());
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      fail('No assessment file was saved.');
    });
    expect((saved as Map)['notes'], 'Cracked wall near the entrance');
    await tester.pumpAndSettle();
    expect(find.text('Assessment saved'), findsOneWidget);
  });

  testWidgets('Lab keeps benchmark results after switching tabs', (
    tester,
  ) async {
    const channel = MethodChannel('rescue_vision/detector');
    final messenger = tester.binding.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'benchmarkPhoto') {
        throw MissingPluginException(call.method);
      }
      return {
        'device': 'Test device',
        'android': '16',
        'width': 640,
        'height': 480,
        'medianMs': 20.0,
        'p95Ms': 27.0,
        'samplesMs': [25.0, 13.0, 30.0],
      };
    });

    await tester.pumpWidget(const RescueVisionApp());
    await tester.tap(find.text('Lab'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose photo and run'));
    await tester.pumpAndSettle();
    expect(find.text('20.0 ms'), findsOneWidget);
    expect(find.text('13.0–30.0 ms'), findsOneWidget);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lab'));
    await tester.pumpAndSettle();
    expect(find.text('20.0 ms'), findsOneWidget);
    expect(find.text('13.0–30.0 ms'), findsOneWidget);
  });

  testWidgets('Diagnostics shows count deltas and exports 35 data rows', (
    tester,
  ) async {
    const channel = MethodChannel('rescue_vision/detector');
    final messenger = tester.binding.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    const conditions = [
      'Original',
      'Low light · mild',
      'Low light · strong',
      'Blur · mild',
      'Blur · strong',
      'Haze · mild',
      'Haze · strong',
    ];
    String? exported;
    var cancelBatch = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'diagnosticPhoto':
          return {
            'device': 'Test device',
            'android': '16',
            'width': 640,
            'height': 480,
            'pixelSha256': 'sample-image',
            'model': 'YOLOv8n (COCO)',
            'modelId': 'yolov8n',
            'modelSha256': List.filled(64, 'a').join(),
            'nmsIou': 0.70,
            'fileName': 'D01.jpg',
            'thresholds': [35, 50, 65, 80, 95],
            'rows': [
              for (final (index, condition) in conditions.indexed)
                {
                  'condition': condition,
                  'settings': 'Test setting',
                  'detectorMs': 20.0,
                  'predictions': [
                    {
                      'label': 'person',
                      'score': 0.95,
                      'left': 0.1,
                      'top': 0.2,
                      'right': 0.6,
                      'bottom': 0.8,
                    },
                  ],
                  'metrics': [
                    for (var threshold = 0; threshold < 5; threshold++)
                      {
                        'count': 8 - index,
                        'meanScore': 0.95,
                        'labels': {'person': 8 - index},
                      },
                  ],
                },
            ],
          };
        case 'diagnosticsBatch':
          if (cancelBatch) {
            cancelBatch = false;
            return null;
          }
          return {
            'photos': [
              {'fileName': 'D02.jpg', 'model': 'EfficientDet-Lite0'},
            ],
            'failures': [],
          };
        case 'exportAssessment':
          exported = (call.arguments as Map)['content'] as String;
          return true;
        default:
          throw MissingPluginException(call.method);
      }
    });

    await tester.pumpWidget(const RescueVisionApp());
    await tester.tap(find.text('Lab'));
    await tester.pumpAndSettle();

    Future<void> tapVisible(String label) async {
      final target = find.text(label);
      await tester.scrollUntilVisible(
        target,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tapVisible('Choose photo for diagnostics');
    await tapVisible('Show change from original');
    expect(find.text('Haze · strong'), findsOneWidget);
    expect(find.text('-6'), findsWidgets);
    await tapVisible('Save diagnostics CSV');

    final lines = const LineSplitter().convert(exported!);
    expect(lines, hasLength(36));
    expect(lines.first, startsWith('"file_name"'));
    expect(lines.last, startsWith('"D01.jpg"'));
    expect(lines.first, contains('count_delta_from_original'));
    expect(lines.first, endsWith('"nms_iou","model_id","model_sha256"'));
    expect(
      lines.last,
      endsWith('"0.7","yolov8n","${List.filled(64, 'a').join()}"'),
    );
    expect(lines.last, contains('"Haze · strong"'));
    expect(lines.last, contains('"95","2","-6"'));
    expect(find.text('Diagnostics CSV saved.'), findsOneWidget);
    await tapVisible('Export predictions JSON');
    final data = jsonDecode(exported!) as Map<String, dynamic>;
    expect(data['decodedPixelSha256'], 'sample-image');
    expect(data['modelId'], 'yolov8n');
    expect(data['modelSha256'], List.filled(64, 'a').join());
    expect(data['nmsIou'], 0.70);
    expect(data['fileName'], 'D01.jpg');
    expect(data['boxCoordinates'], 'normalized');
    expect(data['minimumDetectorConfidence'], 0.35);
    final exportedConditions = data['conditions'] as List;
    expect(exportedConditions, hasLength(7));
    expect(exportedConditions.last['condition'], 'Haze · strong');
    final box = (exportedConditions.last['detections'] as List).single as Map;
    expect(box['label'], 'person');
    expect(box['score'], 0.95);
    expect(box['left'], 0.1);
    expect(box['bottom'], 0.8);

    Future<void> choose(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await choose('Choose multiple photos');
    expect(find.text('Export predictions JSON'), findsOneWidget);
    expect(find.text('Batch results'), findsNothing);

    await choose('Choose multiple photos');
    expect(find.text('Export batch predictions JSON'), findsOneWidget);
    expect(find.text('Export predictions JSON'), findsNothing);
    expect(find.text('Save diagnostics CSV'), findsNothing);

    await choose('Choose photo for diagnostics');
    expect(find.text('Export predictions JSON'), findsOneWidget);
    expect(find.text('Export batch predictions JSON'), findsNothing);
    expect(find.text('Export batch diagnostics CSV'), findsNothing);
  });
}
