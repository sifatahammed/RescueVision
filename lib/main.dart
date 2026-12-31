import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const RescueVisionApp());

String _encodeCsv(List<List<Object?>> rows) {
  return "${rows.map((row) => row.map(_csvCell).join(',')).join('\r\n')}\r\n";
}

String _csvCell(Object? value) {
  final text = value?.toString() ?? '';
  final safe = value is String && RegExp(r'^[\s]*[=+\-@]').hasMatch(text)
      ? "'$text"
      : text;
  final escaped = safe.replaceAll('"', '""');
  return '"$escaped"';
}

class RescueVisionApp extends StatefulWidget {
  const RescueVisionApp({super.key});

  @override
  State<RescueVisionApp> createState() => _RescueVisionAppState();
}

class _RescueVisionAppState extends State<RescueVisionApp> {
  static const _channel = MethodChannel('rescue_vision/detector');
  String? _error;
  bool _busy = false;
  int _section = 0;
  String _detector = 'efficientdet';
  late final Future<bool> _hasYolo = _checkYoloAssets();

  Future<bool> _checkYoloAssets() async {
    try {
      return await _channel.invokeMethod<bool>('photoDiagnosticsHasYolo') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> _pickAndAnalyze(
    BuildContext pageContext, {
    bool useCamera = false,
  }) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>(
        useCamera ? 'captureAndAnalyze' : 'pickAndAnalyze',
        {'model': _detector},
      );
      if (pageContext.mounted && result != null) {
        Navigator.of(pageContext).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => _ImageAnalysisScreen(result: result),
          ),
        );
      }
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message ?? 'Analysis failed.');
    } on MissingPluginException {
      if (mounted) setState(() => _error = 'Photo analysis requires Android.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const mint = Color(0xFF51E3BA);
    const graphite = Color(0xFF101214);
    const muted = Color(0xFFB5BEC2);

    return MaterialApp(
      title: 'Rescue Vision',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: mint,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: graphite,
      ),
      home: Builder(
        builder: (pageContext) => FutureBuilder<bool>(
          future: _hasYolo,
          builder: (context, snapshot) => Scaffold(
            appBar: _section == 2 || snapshot.data != true
                ? null
                : AppBar(
                    toolbarHeight: 46,
                    title: DropdownButton<String>(
                      value: _detector,
                      isExpanded: true,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(
                          value: 'efficientdet',
                          child: Text('Detector · EfficientDet-Lite0'),
                        ),
                        DropdownMenuItem(
                          value: 'yolov8n',
                          child: Text('Detector · YOLOv8n (COCO)'),
                        ),
                      ],
                      onChanged: _busy
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _detector = value);
                              }
                            },
                    ),
                  ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _section,
              onDestinationSelected: (index) {
                if (!_busy) setState(() => _section = index);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.center_focus_strong),
                  label: 'Detect',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history),
                  label: 'History',
                ),
                NavigationDestination(
                  icon: Icon(Icons.science_outlined),
                  label: 'Lab',
                ),
              ],
            ),
            body: SafeArea(
              child: IndexedStack(
                index: _section == 3 ? 1 : 0,
                children: [
                  switch (_section) {
                    1 => _LiveDetectionPage(
                      detector: _detector,
                      onHome: () => setState(() => _section = 0),
                    ),
                    2 => const _AssessmentHistoryPage(),
                    3 => const SizedBox.shrink(),
                    _ => Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 560),
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1A2926),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: const Padding(
                                  padding: EdgeInsets.all(14),
                                  child: Icon(
                                    Icons.center_focus_strong,
                                    color: mint,
                                    size: 30,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 28),
                            const Text(
                              'Rescue Vision',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 48,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -2,
                                height: 1.05,
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Analyze disaster imagery on your device, even offline.',
                              style: TextStyle(
                                color: muted,
                                fontSize: 17,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 30),
                            FilledButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _pickAndAnalyze(pageContext),
                              icon: const Icon(Icons.photo_library_outlined),
                              label: Text(
                                _busy ? 'Analyzing photo…' : 'Choose photo',
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: mint,
                                foregroundColor: graphite,
                                minimumSize: const Size.fromHeight(58),
                                textStyle: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _pickAndAnalyze(
                                      pageContext,
                                      useCamera: true,
                                    ),
                              icon: const Icon(Icons.photo_camera_outlined),
                              label: const Text('Take photo'),
                            ),
                            if (_busy) ...[
                              const SizedBox(height: 12),
                              const LinearProgressIndicator(
                                semanticsLabel: 'Analysis in progress',
                              ),
                            ],
                            if (_error case final error?) ...[
                              const SizedBox(height: 12),
                              Text(
                                error,
                                style: const TextStyle(
                                  color: Color(0xFFFFB4AB),
                                ),
                              ),
                            ],
                            const SizedBox(height: 28),
                            const Divider(color: Color(0xFF364044), height: 1),
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(
                                Icons.offline_bolt_outlined,
                                color: mint,
                              ),
                              title: const Text('Offline detection'),
                              subtitle: Text(
                                _detector == 'yolov8n'
                                    ? 'YOLOv8n (COCO)'
                                    : 'EfficientDet-Lite0 baseline',
                                style: const TextStyle(color: muted),
                              ),
                            ),
                            const Divider(color: Color(0xFF364044), height: 1),
                            const SizedBox(height: 20),
                            const Text(
                              'Research prototype. Verify detections yourself.',
                              style: TextStyle(color: muted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ),
                  },
                  _ResearchLabPage(detector: _detector),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionPage extends StatelessWidget {
  const _SectionPage({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 24),
          ...children,
        ],
      ),
    ),
  );
}

class _LiveDetectionPage extends StatelessWidget {
  const _LiveDetectionPage({required this.onHome, required this.detector});
  final String detector;
  final VoidCallback onHome;

  Future<void> _openCamera(BuildContext context) async {
    const channel = MethodChannel('rescue_vision/detector');
    try {
      final result = await channel.invokeMapMethod<Object?, Object?>(
        'openLiveDetection',
        {'model': detector},
      );
      if (context.mounted && result != null) {
        Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => _ImageAnalysisScreen(result: result),
          ),
        );
      }
    } on PlatformException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message ?? 'Could not open live detection.'),
          ),
        );
      }
    } on MissingPluginException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Live detection requires Android.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => _SectionPage(
    title: 'Live Detection',
    children: [
      AspectRatio(
        aspectRatio: 4 / 3,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF191E21),
            border: Border.all(color: const Color(0xFF364044)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Center(
            child: Icon(
              Icons.center_focus_strong,
              size: 56,
              color: Color(0xFF51E3BA),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      const Text(
        'Use the rear camera for offline detection. Frames are analyzed on the device.',
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: () => _openCamera(context),
        icon: const Icon(Icons.videocam_outlined),
        label: const Text('Start live camera'),
      ),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: onHome,
        icon: const Icon(Icons.photo_library_outlined),
        label: const Text('Go to photo analysis'),
      ),
    ],
  );
}

class _AssessmentHistoryPage extends StatefulWidget {
  const _AssessmentHistoryPage();

  @override
  State<_AssessmentHistoryPage> createState() => _AssessmentHistoryPageState();
}

class _AssessmentHistoryPageState extends State<_AssessmentHistoryPage> {
  late Future<List<File>> _files = _listAssessments();
  bool _opening = false;
  bool _newestFirst = true;
  bool _deleting = false;

  Future<void> _delete(File file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this assessment?'),
        content: const Text(
          'This removes the saved photo and detections from Rescue Vision.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _deleting = true);
    try {
      await file.delete();
      if (mounted) {
        setState(() => _files = _listAssessments());
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Assessment deleted.')));
      }
    } on FileSystemException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete this assessment.')),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _open(File file) async {
    setState(() => _opening = true);
    try {
      final assessment =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      assessment['image'] = base64Decode(assessment['image'] as String);
      assessment['savedAt'] ??= int.tryParse(
        file.uri.pathSegments.last.replaceFirst('.json', ''),
      );
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => _ImageAnalysisScreen(result: assessment, saved: true),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open this assessment.')),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<File>>(
    future: _files,
    builder: (context, snapshot) => _SectionPage(
      title: 'Assessment History',
      children: [
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed:
                  _opening ||
                      _deleting ||
                      snapshot.connectionState != ConnectionState.done
                  ? null
                  : () => setState(() => _files = _listAssessments()),
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
            if (snapshot.hasData && snapshot.data!.length > 1)
              OutlinedButton.icon(
                onPressed: () => setState(() => _newestFirst = !_newestFirst),
                icon: const Icon(Icons.swap_vert),
                label: Text(_newestFirst ? 'Newest first' : 'Oldest first'),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (snapshot.connectionState != ConnectionState.done)
          const LinearProgressIndicator()
        else if (snapshot.hasError)
          ListTile(
            title: const Text('Could not load assessments'),
            trailing: TextButton(
              onPressed: () => setState(() => _files = _listAssessments()),
              child: const Text('Retry'),
            ),
          )
        else if (snapshot.data!.isEmpty)
          const Card(
            child: ListTile(
              leading: Icon(Icons.history),
              title: Text('No saved assessments'),
              subtitle: Text(
                'Save a result from Image Analysis to find it here.',
              ),
            ),
          )
        else
          for (final file
              in (_newestFirst ? snapshot.data! : snapshot.data!.reversed))
            Card(
              child: ListTile(
                leading: const Icon(Icons.photo_outlined),
                title: Text(_assessmentTime(context, file)),
                trailing: IconButton(
                  tooltip: 'Delete assessment',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _opening || _deleting ? null : () => _delete(file),
                ),
                onTap: _opening || _deleting ? null : () => _open(file),
              ),
            ),
      ],
    ),
  );

  String _assessmentTime(BuildContext context, File file) {
    final name = file.uri.pathSegments.last;
    final timestamp = int.tryParse(name.substring(0, name.length - 5));
    if (timestamp == null) return 'Saved assessment';
    final date = DateTime.fromMicrosecondsSinceEpoch(timestamp);
    final localizations = MaterialLocalizations.of(context);
    return '${localizations.formatMediumDate(date)} · '
        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
  }
}

Future<Directory> _assessmentDirectory() async {
  const channel = MethodChannel('rescue_vision/detector');
  final path = await channel.invokeMethod<String>('assessmentDirectory');
  if (path == null) throw StateError('Assessment storage is unavailable.');
  return Directory(path).create(recursive: true);
}

Future<List<File>> _listAssessments() async {
  final directory = await _assessmentDirectory();
  final files = await directory
      .list()
      .where((entry) => entry is File && entry.path.endsWith('.json'))
      .cast<File>()
      .toList();
  return files..sort((a, b) => b.path.compareTo(a.path));
}

class _ResearchLabPage extends StatefulWidget {
  const _ResearchLabPage({required this.detector});
  final String detector;

  @override
  State<_ResearchLabPage> createState() => _ResearchLabPageState();
}

class _ResearchLabPageState extends State<_ResearchLabPage> {
  static const _channel = MethodChannel('rescue_vision/detector');
  Map<Object?, Object?>? _results;
  String? _error;
  bool _running = false;
  bool _exportingBenchmark = false;

  Future<void> _runBenchmark() async {
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>(
        'benchmarkPhoto',
        {'model': widget.detector},
      );
      if (mounted && result != null) {
        setState(
          () => _results = {
            ...result,
            'completedAtUtc': DateTime.now().toUtc().toIso8601String(),
          },
        );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _error = error.message ?? 'Benchmark failed.');
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() => _error = 'Device benchmarking requires Android.');
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _saveBenchmark(Map<Object?, Object?> result) async {
    setState(() {
      _exportingBenchmark = true;
      _error = null;
    });
    try {
      final samples = (result['samplesMs'] as List).cast<num>();
      final runTime = result['completedAtUtc'] as String;
      final metadata = [
        runTime,
        result['model'] ?? 'EfficientDet-Lite0',
        'CPU',
        result['device'],
        result['android'],
        result['width'],
        result['height'],
        result['warmupRuns'],
        samples.length,
        result['medianMs'],
        result['p95Ms'],
      ];
      final rows = [
        [
          'completed_at_utc',
          'model',
          'delegate',
          'device',
          'android',
          'image_width',
          'image_height',
          'warmup_runs',
          'timed_runs',
          'median_ms',
          'p95_ms',
          'run_index',
          'latency_ms',
        ],
        for (final (i, sample) in samples.indexed) [...metadata, i + 1, sample],
      ];
      final saved = await _channel.invokeMethod<bool>('exportAssessment', {
        'name':
            'rescue-vision-benchmark-${DateTime.now().microsecondsSinceEpoch}.csv',
        'mime': 'text/csv',
        'content': _encodeCsv(rows),
      });
      if (mounted && saved == true) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Benchmark CSV saved.')));
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not save the benchmark CSV.');
    } finally {
      if (mounted) setState(() => _exportingBenchmark = false);
    }
  }

  Future<void> _copySummary(Map<Object?, Object?> result) async {
    final summary = [
      "Rescue Vision · ${result['model'] ?? 'EfficientDet-Lite0'} (CPU)",
      '${result['device']} · Android ${result['android']}',
      '${result['width']} × ${result['height']} decoded pixels',
      'Median: ${_latency('medianMs')}',
      '95th percentile: ${_latency('p95Ms')}',
      'Fastest–slowest: ${_latencyRange()}',
      'Detector call only',
    ].join('\n');
    try {
      await Clipboard.setData(ClipboardData(text: summary));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Benchmark summary copied.')),
      );
    } on PlatformException {
      if (mounted) {
        setState(() => _error = 'Could not copy the benchmark summary.');
      }
    }
  }

  String _latencyRange() {
    final samples = (_results?['samplesMs'] as List?)?.cast<num>();
    if (samples == null || samples.isEmpty) return '—';
    final fastest = samples.reduce((a, b) => a < b ? a : b);
    final slowest = samples.reduce((a, b) => a > b ? a : b);
    return '${fastest.toStringAsFixed(1)}–${slowest.toStringAsFixed(1)} ms';
  }

  String _latency(String key) {
    final value = _results?[key] as num?;
    return value == null ? '—' : '${value.toStringAsFixed(1)} ms';
  }

  @override
  Widget build(BuildContext context) => _SectionPage(
    title: 'Research Lab',
    children: [
      Card(
        child: ListTile(
          leading: const Icon(Icons.memory_outlined),
          title: Text(
            widget.detector == 'yolov8n'
                ? 'YOLOv8n (COCO)'
                : 'EfficientDet-Lite0',
          ),
          subtitle: const Text('Selected detector · CPU'),
        ),
      ),
      const SizedBox(height: 24),
      Text('Device benchmark', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text(
        'Choose one local photo for 10 warm-up runs and 50 timed runs.',
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: _running || _exportingBenchmark ? null : _runBenchmark,
        icon: const Icon(Icons.speed),
        label: Text(
          _running ? 'Benchmark in progress…' : 'Choose photo and run',
        ),
      ),
      if (_running)
        const LinearProgressIndicator(semanticsLabel: 'Benchmark in progress'),
      if (_error case final error?)
        Text(
          error,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      const SizedBox(height: 12),
      Card(
        child: Column(
          children: [
            ListTile(
              title: const Text('Median latency'),
              trailing: Text(_latency('medianMs')),
            ),
            const Divider(height: 1),
            ListTile(
              title: const Text('95th-percentile latency'),
              trailing: Text(_latency('p95Ms')),
            ),
            const Divider(height: 1),
            ListTile(
              title: const Text('Fastest–slowest run'),
              trailing: Text(_latencyRange()),
            ),
          ],
        ),
      ),
      if (_results case final result?) ...[
        const SizedBox(height: 8),
        Text('${result['device']} · Android ${result['android']}'),
        Text('${result['width']} × ${result['height']} decoded pixels'),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _running || _exportingBenchmark
              ? null
              : () => _saveBenchmark(result),
          icon: const Icon(Icons.download_outlined),
          label: const Text('Save benchmark CSV'),
        ),
        OutlinedButton.icon(
          onPressed: _running ? null : () => _copySummary(result),
          icon: const Icon(Icons.copy_outlined),
          label: const Text('Copy benchmark summary'),
        ),
      ],
      const SizedBox(height: 8),
      const Text(
        'Timing covers the detector call. Photo decoding and screen rendering are excluded.',
      ),
      const SizedBox(height: 24),
      _PhotoDiagnostics(detector: widget.detector),
    ],
  );
}

class _PhotoDiagnostics extends StatefulWidget {
  const _PhotoDiagnostics({required this.detector});
  final String detector;

  @override
  State<_PhotoDiagnostics> createState() => _PhotoDiagnosticsState();
}

class _PhotoDiagnosticsState extends State<_PhotoDiagnostics> {
  static const _channel = MethodChannel('rescue_vision/detector');
  Map<Object?, Object?>? _result;
  Map<Object?, Object?>? _batch;
  bool _busy = false;
  bool _showDelta = false;
  String _labModel = '';
  late final Future<List<Map<Object?, Object?>>> _buildingModels =
      _loadBuildingModels();

  Future<List<Map<Object?, Object?>>> _loadBuildingModels() async {
    try {
      final models = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'photoDiagnosticsBuildingModels',
      );
      return models ?? [];
    } on PlatformException {
      return [];
    } on MissingPluginException {
      return [];
    }
  }

  String? _message;

  Future<void> _run() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>(
        'diagnosticPhoto',
        {'model': _labModel.isEmpty ? widget.detector : _labModel},
      );
      if (mounted && result != null) {
        setState(() {
          _result = result;
          _batch = null;
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _message = error.message ?? 'Diagnostics failed.');
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() => _message = 'Photo diagnostics require Android.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _runBatch() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final batch = await _channel.invokeMapMethod<Object?, Object?>(
        'diagnosticsBatch',
        {'model': _labModel.isEmpty ? widget.detector : _labModel},
      );
      if (mounted && batch != null) {
        setState(() {
          _batch = batch;
          _result = null;
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _message = error.message ?? 'Batch diagnostics failed.');
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() => _message = 'Batch diagnostics require Android.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Map<String, Object?> _predictionRecord(Map result) => {
    'schemaVersion': 1,
    'model': result['model'] ?? 'EfficientDet-Lite0',
    if (result['modelId'] case final String id) 'modelId': id,
    if (result['modelSha256'] case final String hash) 'modelSha256': hash,
    'device': result['device'],
    'android': result['android'],
    'imageWidth': result['width'],
    'imageHeight': result['height'],
    'decodedPixelSha256': result['pixelSha256'],
    'boxCoordinates': 'normalized',
    'minimumDetectorConfidence': result['minimumDetectorConfidence'] ?? 0.35,
    if (result['nmsIou'] case final num nmsIou) 'nmsIou': nmsIou,
    'maxDetectorResults': result['maxDetectorResults'] ?? 10,
    'thresholdsPercent': result['thresholds'],
    if (result['fileName'] case final String name) 'fileName': name,
    'conditions': [
      for (final row in (result['rows'] as List).cast<Map>())
        {
          'condition': row['condition'],
          'settings': row['settings'],
          'detections': row['predictions'],
        },
    ],
  };

  Future<void> _exportBatch(
    Map<Object?, Object?> batch, {
    bool csv = false,
  }) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final photos = (batch['photos'] as List).cast<Map>();
      final content = csv
          ? _diagnosticsCsv(photos)
          : const JsonEncoder.withIndent('  ').convert({
              'schemaVersion': 1,
              'photos': photos.map(_predictionRecord).toList(),
              'failures': (batch['failures'] as List)
                  .cast<Map>()
                  .map((entry) => Map<String, Object?>.from(entry))
                  .toList(),
            });
      final saved = await _channel.invokeMethod<bool>('exportAssessment', {
        'name':
            'rescue-vision-batch-${DateTime.now().microsecondsSinceEpoch}.${csv ? 'csv' : 'json'}',
        'mime': csv ? 'text/csv' : 'application/json',
        'content': content,
      });
      if (mounted && saved == true) {
        setState(
          () => _message = csv
              ? 'Batch diagnostics CSV saved.'
              : 'Batch predictions JSON saved.',
        );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _message = error.message ?? 'Could not save batch predictions.',
        );
      }
    } on MissingPluginException {
      if (mounted) setState(() => _message = 'Batch export requires Android.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _diagnosticsCsv(Iterable<Map> images) => _encodeCsv([
    [
      'file_name',
      'model',
      'device',
      'android',
      'width',
      'height',
      'decoded_pixel_sha256',
      'condition',
      'condition_settings',
      'minimum_confidence_percent',
      'detection_count',
      'count_delta_from_original',
      'mean_detection_confidence',
      'label_counts_json',
      'condition_detector_ms',
      'max_detector_results',
      'nms_iou',
      'model_id',
      'model_sha256',
    ],
    for (final image in images) ..._diagnosticsCsvRows(image),
  ]);

  Iterable<List<Object?>> _diagnosticsCsvRows(Map image) sync* {
    final thresholds = (image['thresholds'] as List).cast<int>();
    final conditions = (image['rows'] as List).cast<Map>();
    final original = conditions.first;
    for (final row in conditions) {
      for (final (index, threshold) in thresholds.indexed) {
        final metric = _metric(row, index);
        yield [
          image['fileName'],
          image['model'] ?? 'EfficientDet-Lite0',
          image['device'],
          image['android'],
          image['width'],
          image['height'],
          image['pixelSha256'],
          row['condition'],
          row['settings'],
          threshold,
          metric['count'],
          (metric['count'] as int) - (_metric(original, index)['count'] as int),
          metric['meanScore'],
          jsonEncode(Map<String, Object?>.from(metric['labels'] as Map)),
          row['detectorMs'],
          image['maxDetectorResults'] ?? 10,
          image['nmsIou'],
          image['modelId'],
          image['modelSha256'],
        ];
      }
    }
  }

  Map _metric(Map row, int index) => (row['metrics'] as List)[index] as Map;

  String _labels(Map metric) {
    final labels = metric['labels'] as Map;
    if (labels.isEmpty) return 'None';
    return labels.entries
        .map((entry) => '${entry.key}: ${entry.value}')
        .join(', ');
  }

  String _difference(int value) => value > 0 ? '+$value' : '$value';

  Future<void> _export(
    Map<Object?, Object?> result, {
    bool predictions = false,
  }) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final content = predictions
          ? const JsonEncoder.withIndent('  ')
                .convert(_predictionRecord(result))
          : _diagnosticsCsv([result]);
      final saved = await _channel.invokeMethod<bool>('exportAssessment', {
        'name':
            'rescue-vision-diagnostics-${DateTime.now().microsecondsSinceEpoch}.${predictions ? 'json' : 'csv'}',
        'mime': predictions ? 'application/json' : 'text/csv',
        'content': content,
      });
      if (mounted && saved == true) {
        setState(
          () => _message = predictions
              ? 'Predictions JSON saved.'
              : 'Diagnostics CSV saved.',
        );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _message =
              error.message ?? 'Could not save the diagnostics export.',
        );
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() => _message = 'Diagnostics export requires Android.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy(Map<Object?, Object?> result) async {
    final thresholds = (result['thresholds'] as List).cast<int>();
    final rows = (result['rows'] as List).cast<Map>();
    final summary = [
      "Rescue Vision photo diagnostics · ${result['model'] ?? 'EfficientDet-Lite0'}",
      '${result['device']} · Android ${result['android']}',
      '${result['width']} × ${result['height']} decoded pixels',
      'Decoded pixel SHA-256: ${result['pixelSha256']}',
      'Detection counts (up to ${result['maxDetectorResults'] ?? 10}) at ${thresholds.map((value) => '$value%').join(', ')}:',
      for (final row in rows)
        "${row['condition']}: ${(row['metrics'] as List).map((metric) => (metric as Map)['count']).join(', ')}",
    ].join('\n');
    try {
      await Clipboard.setData(ClipboardData(text: summary));
      if (mounted) setState(() => _message = 'Diagnostics summary copied.');
    } on PlatformException {
      if (mounted) {
        setState(() => _message = 'Could not copy the diagnostics summary.');
      }
    }
  }

  Widget _table(Map<Object?, Object?> result) {
    final thresholds = (result['thresholds'] as List).cast<int>();
    final conditions = (result['rows'] as List).cast<Map>();
    final original = conditions.first;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: [
          const DataColumn(label: Text('Condition')),
          for (final threshold in thresholds)
            DataColumn(label: Text('$threshold%'), numeric: true),
        ],
        rows: [
          for (final row in conditions)
            DataRow(
              cells: [
                DataCell(Text(row['condition'] as String)),
                for (final (index, _) in thresholds.indexed)
                  DataCell(
                    Text(
                      _showDelta
                          ? _difference(
                              (_metric(row, index)['count'] as int) -
                                  (_metric(original, index)['count'] as int),
                            )
                          : '${_metric(row, index)['count']}',
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Photo diagnostics',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Compare an original photo with mild and strong simulations of low light, blur, and haze. Each condition requests up to 30 detections.',
        ),
        const SizedBox(height: 8),
        FutureBuilder<List<Map<Object?, Object?>>>(
          future: _buildingModels,
          builder: (context, snapshot) {
            final models = snapshot.data;
            if (models == null || models.isEmpty) {
              return const SizedBox.shrink();
            }
            return DropdownButtonFormField<String>(
              initialValue: _labModel,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Diagnostics model'),
              items: [
                const DropdownMenuItem(
                  value: '',
                  child: Text('Use main detector'),
                ),
                for (final model in models)
                  DropdownMenuItem(
                    value: model['id'] as String,
                    child: Text(
                      "${model['name']} · ${model['confidencePercent']}% confidence · ${(model['nmsIou'] as num).toStringAsFixed(2)} NMS IoU",
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) => setState(() => _labModel = value ?? ''),
            );
          },
        ),
        OutlinedButton.icon(
          onPressed: _busy ? null : _run,
          icon: const Icon(Icons.analytics_outlined),
          label: const Text('Choose photo for diagnostics'),
        ),
        OutlinedButton.icon(
          onPressed: _busy ? null : _runBatch,
          icon: const Icon(Icons.photo_library_outlined),
          label: const Text('Choose multiple photos'),
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_message case final message?) Text(message),
        if (_batch case final batch?) ...[
          const SizedBox(height: 16),
          Text('Batch results', style: Theme.of(context).textTheme.titleMedium),
          if ((batch['photos'] as List).firstOrNull case final Map first)
            Text("Batch model: ${first['model'] ?? 'EfficientDet-Lite0'}"),
          Text(
            "${(batch['photos'] as List).length} analyzed · ${(batch['failures'] as List).length} failed",
          ),
          for (final failure in (batch['failures'] as List).cast<Map>())
            Text("${failure['fileName']}: ${failure['reason']}"),
          FilledButton.icon(
            onPressed: _busy || (batch['photos'] as List).isEmpty
                ? null
                : () => _exportBatch(batch),
            icon: const Icon(Icons.data_object),
            label: const Text('Export batch predictions JSON'),
          ),
          OutlinedButton.icon(
            onPressed: _busy || (batch['photos'] as List).isEmpty
                ? null
                : () => _exportBatch(batch, csv: true),
            icon: const Icon(Icons.download_outlined),
            label: const Text('Export batch diagnostics CSV'),
          ),
        ],
        if (result != null) ...[
          const SizedBox(height: 16),
          Text(
            result['fileName'] as String? ?? 'Photo result',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text("Result model: ${result['model'] ?? 'EfficientDet-Lite0'}"),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Show change from original'),
            value: _showDelta,
            onChanged: (value) => setState(() => _showDelta = value),
          ),
          _table(result),
          ExpansionTile(
            title: Text(
              "Condition details at ${(result['thresholds'] as List).first}%",
            ),
            children: [
              for (final row in (result['rows'] as List).cast<Map>())
                ListTile(
                  title: Text(row['condition'] as String),
                  subtitle: Text(
                    [
                      row['settings'] as String,
                      'Labels: ${_labels(_metric(row, 0))}',
                      'Mean confidence: ${_confidenceText(_metric(row, 0)['meanScore'] as num?)}',
                      'Detector call: ${(row['detectorMs'] as num).toStringAsFixed(1)} ms (one run)',
                    ].join('\n'),
                  ),
                ),
            ],
          ),
          ExpansionTile(
            title: const Text('Image and device details'),
            children: [
              ListTile(
                title: Text(
                  "${result['width']} × ${result['height']} decoded pixels",
                ),
                subtitle: Text(
                  "${result['device']} · Android ${result['android']}",
                ),
              ),
              ListTile(
                title: const Text('Decoded pixel SHA-256'),
                subtitle: SelectableText(result['pixelSha256'] as String),
              ),
            ],
          ),
          const Text(
            'Detection counts and confidence describe model behavior. Accuracy requires ground-truth annotations.',
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _export(result),
            icon: const Icon(Icons.download_outlined),
            label: const Text('Save diagnostics CSV'),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _export(result, predictions: true),
            icon: const Icon(Icons.data_object),
            label: const Text('Export predictions JSON'),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : () => _copy(result),
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Copy diagnostics summary'),
          ),
        ],
      ],
    );
  }

  String _confidenceText(num? score) =>
      score == null ? '—' : '${(score * 100).toStringAsFixed(1)}%';
}

class _ImageAnalysisScreen extends StatefulWidget {
  const _ImageAnalysisScreen({required this.result, this.saved = false});

  final Map<Object?, Object?> result;
  final bool saved;

  @override
  State<_ImageAnalysisScreen> createState() => _ImageAnalysisScreenState();
}

class _ImageAnalysisScreenState extends State<_ImageAnalysisScreen> {
  static const _minimumConfidence = 0.35;
  late bool _saved = widget.saved;
  bool _showDetectionBoxes = true;
  late double _confidenceThreshold =
      (widget.result['confidenceThreshold'] as num?)?.toDouble() ??
      _minimumConfidence;
  bool _saving = false;

  bool _exporting = false;
  bool _includeLocationInExport = false;
  late int? _savedAt = widget.result['savedAt'] as int?;

  late final TextEditingController _notes = TextEditingController(
    text: widget.result['notes'] as String? ?? '',
  );

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _export({required bool csv}) async {
    setState(() => _exporting = true);
    try {
      final elapsed = _savedAt;
      final savedAt = elapsed == null
          ? null
          : DateTime.fromMicrosecondsSinceEpoch(
              elapsed,
              isUtc: true,
            ).toIso8601String();
      final model = widget.result['model'] as String? ?? 'EfficientDet-Lite0';
      final detections = (widget.result['detections'] as List)
          .cast<Map>()
          .where(
            (item) =>
                (item['score'] as num) + 0.0000001 >= _confidenceThreshold,
          )
          .map((item) => Map<String, Object?>.from(item))
          .toList();
      final width = widget.result['width'];
      final height = widget.result['height'];
      final notes = _notes.text.trim();
      final location = _includeLocationInExport ? _location : null;
      final gpsFields = [
        location?['latitude'],
        location?['longitude'],
        location?['accuracyMeters'],
        location?['source'],
      ];
      final metadata = [savedAt, model, _confidenceThreshold, width, height];
      final rows = [
        [
          'saved_at_utc',
          'model',
          'minimum_confidence',
          'image_width',
          'image_height',
          'label',
          'score',
          'left',
          'top',
          'right',
          'bottom',
          'notes',
          'latitude',
          'longitude',
          'accuracy_m',
          'location_source',
        ],
        if (detections.isEmpty)
          [...metadata, '', '', '', '', '', '', notes, ...gpsFields],
        for (final item in detections)
          [
            ...metadata,
            item['label'],
            item['score'],
            item['left'],
            item['top'],
            item['right'],
            item['bottom'],
            notes,
            ...gpsFields,
          ],
      ];
      final content = csv
          ? _encodeCsv(rows)
          : const JsonEncoder.withIndent('  ').convert({
              'savedAtUtc': savedAt,
              'model': model,
              'minimumConfidence': _confidenceThreshold,
              'imageWidth': width,
              'imageHeight': height,
              'boxCoordinates': 'normalized',
              'notes': notes,
              if (location != null)
                'location': Map<String, Object?>.from(location),
              'detections': detections,
            });
      const channel = MethodChannel('rescue_vision/detector');
      final exported = await channel.invokeMethod<bool>('exportAssessment', {
        'name':
            'rescue-vision-${elapsed ?? DateTime.now().microsecondsSinceEpoch}.${csv ? 'csv' : 'json'}',
        'mime': csv ? 'text/csv' : 'application/json',
        'content': content,
      });
      if (mounted && exported == true) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Export saved.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not export this assessment.')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  late Map<Object?, Object?>? _location =
      widget.result['location'] as Map<Object?, Object?>?;
  bool _locating = false;
  String? _locationMessage;

  Future<void> _useLocation() async {
    setState(() {
      _locating = true;
      _locationMessage = null;
    });
    try {
      const channel = MethodChannel('rescue_vision/detector');
      final location = await channel.invokeMapMethod<Object?, Object?>(
        'assessmentLocation',
      );
      if (mounted && location != null) setState(() => _location = location);
    } on PlatformException catch (error) {
      if (mounted) {
        setState(
          () => _locationMessage = error.message ?? 'Location unavailable.',
        );
      }
    } on MissingPluginException {
      if (mounted) {
        setState(() => _locationMessage = 'Location capture requires Android.');
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  String _describeLocation(Map<Object?, Object?> location) {
    final latitude = (location['latitude'] as num).toStringAsFixed(5);
    final longitude = (location['longitude'] as num).toStringAsFixed(5);
    final accuracy = location['accuracyMeters'] as num?;
    final accuracyText = accuracy == null
        ? 'Accuracy unavailable'
        : 'Accuracy ±${accuracy.toStringAsFixed(0)} m';
    return '$latitude, $longitude · GPS · $accuracyText';
  }

  Future<void> _save() async {
    final notes = _notes.text.trim();
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final directory = await _assessmentDirectory();
      final timestamp = DateTime.now().microsecondsSinceEpoch;
      final path = '${directory.path}/$timestamp.json';
      final temporary = File('$path.tmp');
      try {
        await temporary.writeAsString(
          jsonEncode({
            'image': base64Encode(widget.result['image'] as Uint8List),
            'width': widget.result['width'],
            'height': widget.result['height'],
            'detections': (widget.result['detections'] as List)
                .map((item) => Map<String, Object?>.from(item as Map))
                .toList(),
            'model': widget.result['model'] ?? 'EfficientDet-Lite0',
            'confidenceThreshold': _confidenceThreshold,
            'savedAt': timestamp,
            'notes': notes,
            if (_location case final location?)
              'location': Map<String, Object?>.from(location),
          }),
          flush: true,
        );
        await temporary.rename(path);
      } finally {
        if (await temporary.exists()) await temporary.delete();
      }
      if (mounted) {
        setState(() {
          _savedAt = timestamp;
          _saved = true;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save this assessment.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const muted = Color(0xFFB5BEC2);
    return Scaffold(
      appBar: AppBar(title: const Text('Image Analysis')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              children: [
                Text(
                  "${widget.result['model'] ?? 'EfficientDet-Lite0'} · On-device analysis",
                  style: const TextStyle(color: muted),
                ),
                const SizedBox(height: 16),
                Text(
                  'Minimum confidence: ${(_confidenceThreshold * 100).round()}%',
                ),
                if (!widget.saved)
                  Slider(
                    value: _confidenceThreshold,
                    min: _minimumConfidence,
                    max: 1,
                    divisions: 13,
                    label: '${(_confidenceThreshold * 100).round()}%',
                    onChanged: _saved || _saving
                        ? null
                        : (value) =>
                              setState(() => _confidenceThreshold = value),
                  ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Show detection boxes'),
                  value: _showDetectionBoxes,
                  onChanged: (value) =>
                      setState(() => _showDetectionBoxes = value),
                ),
                _AnalysisResult(
                  showBoxes: _showDetectionBoxes,
                  result: {
                    ...widget.result,
                    'detections': (widget.result['detections'] as List)
                        .cast<Map>()
                        .where(
                          (detection) =>
                              (detection['score'] as num) + 0.0000001 >=
                              _confidenceThreshold,
                        )
                        .toList(),
                  },
                ),
                const SizedBox(height: 24),
                if (!_saved || _notes.text.trim().isNotEmpty) ...[
                  TextField(
                    controller: _notes,
                    readOnly: _saved || _saving,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: _saved ? null : 500,
                    decoration: InputDecoration(
                      labelText: _saved
                          ? 'Assessment notes'
                          : 'Assessment notes (optional)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (_location case final location?)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.location_on_outlined),
                    title: const Text('Assessment location'),
                    subtitle: Text(_describeLocation(location)),
                    trailing: _saved || _saving || _locating
                        ? null
                        : IconButton(
                            tooltip: 'Remove location',
                            onPressed: () => setState(() {
                              _location = null;
                              _locationMessage = null;
                            }),
                            icon: const Icon(Icons.close),
                          ),
                  ),
                if (!_saved && _location == null)
                  OutlinedButton.icon(
                    onPressed: _locating || _saving ? null : _useLocation,
                    icon: const Icon(Icons.my_location),
                    label: Text(
                      _locating
                          ? 'Getting GPS location…'
                          : 'Use current location',
                    ),
                  ),
                if (_locationMessage case final message?) Text(message),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _saved || _saving || _locating ? null : _save,
                  icon: Icon(_saved ? Icons.check : Icons.save_outlined),
                  label: Text(
                    _saved
                        ? 'Assessment saved'
                        : _saving
                        ? 'Saving…'
                        : 'Save assessment',
                  ),
                ),
                if (_saved) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Exports include detections, settings, and any assessment notes.',
                  ),
                  if (_location != null)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Include GPS in export'),
                      subtitle: const Text(
                        'Adds coordinates, accuracy, and location source.',
                      ),
                      value: _includeLocationInExport,
                      onChanged: _exporting
                          ? null
                          : (value) => setState(
                              () => _includeLocationInExport = value,
                            ),
                    ),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: _exporting
                            ? null
                            : () => _export(csv: false),
                        child: const Text('Export JSON'),
                      ),
                      OutlinedButton(
                        onPressed: _exporting ? null : () => _export(csv: true),
                        child: const Text('Export CSV'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 24),
                const Text(
                  'Research prototype. Verify detections yourself.',
                  style: TextStyle(color: muted, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AnalysisResult extends StatelessWidget {
  const _AnalysisResult({required this.result, required this.showBoxes});

  final bool showBoxes;

  final Map<Object?, Object?> result;

  @override
  Widget build(BuildContext context) {
    final detections = (result['detections'] as List).cast<Map>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _photoPreview(detections),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.fullscreen),
          label: const Text('Zoom photo'),
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute<void>(
              builder: (_) => _ZoomPhotoPage(photo: _photoPreview(detections)),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Detections (${detections.length})',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        if (detections.isEmpty)
          const Text('No objects met the confidence threshold.'),
        for (final detection in detections)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.center_focus_weak),
            title: Text(detection['label'] as String),
            trailing: Text(_confidence(detection)),
          ),
      ],
    );
  }

  Widget _photoPreview(List<Map> detections) => AspectRatio(
    aspectRatio: (result['width'] as int) / (result['height'] as int),
    child: LayoutBuilder(
      builder: (context, constraints) => Stack(
        fit: StackFit.expand,
        children: [
          Image.memory(result['image'] as Uint8List, fit: BoxFit.fill),
          for (final detection in (showBoxes ? detections : const <Map>[]))
            Positioned.fromRect(
              rect: Rect.fromLTRB(
                (detection['left'] as double) * constraints.maxWidth,
                (detection['top'] as double) * constraints.maxHeight,
                (detection['right'] as double) * constraints.maxWidth,
                (detection['bottom'] as double) * constraints.maxHeight,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.lightGreenAccent, width: 2),
                ),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ColoredBox(
                      color: Colors.black87,
                      child: Text(
                        _label(detection),
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  String _label(Map detection) =>
      '${detection['label']} ${_confidence(detection)}';

  String _confidence(Map detection) =>
      '${((detection['score'] as num) * 100).toStringAsFixed(0)}%';
}

class _ZoomPhotoPage extends StatefulWidget {
  const _ZoomPhotoPage({required this.photo});

  final Widget photo;

  @override
  State<_ZoomPhotoPage> createState() => _ZoomPhotoPageState();
}

class _ZoomPhotoPageState extends State<_ZoomPhotoPage> {
  final _transform = TransformationController();

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Photo preview'),
      actions: [
        IconButton(
          tooltip: 'Reset zoom',
          onPressed: () => _transform.value = Matrix4.identity(),
          icon: const Icon(Icons.center_focus_strong),
        ),
      ],
    ),
    body: SafeArea(
      top: false,
      child: InteractiveViewer(
        transformationController: _transform,
        maxScale: 5,
        child: Center(child: widget.photo),
      ),
    ),
  );
}
