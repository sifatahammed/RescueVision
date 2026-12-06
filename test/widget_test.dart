import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rescue_vision/main.dart';

void main() {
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
}
