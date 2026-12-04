import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const RescueVisionApp());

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

  Future<void> _pickAndAnalyze(BuildContext pageContext, {bool useCamera = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>(
        useCamera ? 'captureAndAnalyze' : 'pickAndAnalyze',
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
      home: Builder(builder: (pageContext) => Scaffold(
        bottomNavigationBar: NavigationBar(
          selectedIndex: _section,
          onDestinationSelected: (index) {
            if (!_busy) setState(() => _section = index);
          },
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.center_focus_strong), label: 'Detect'),
            NavigationDestination(icon: Icon(Icons.history), label: 'History'),
            NavigationDestination(icon: Icon(Icons.science_outlined), label: 'Lab'),
          ],
        ),
        body: SafeArea(
          child: switch (_section) {
            1 => _LiveDetectionPage(onHome: () => setState(() => _section = 0)),
            2 => const _AssessmentHistoryPage(),
            3 => const _ResearchLabPage(),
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
                    style: TextStyle(color: muted, fontSize: 17, height: 1.45),
                  ),
                  const SizedBox(height: 30),
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _pickAndAnalyze(pageContext),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(_busy ? 'Analyzing photo…' : 'Choose photo'),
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
                        : () => _pickAndAnalyze(pageContext, useCamera: true),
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
                      style: const TextStyle(color: Color(0xFFFFB4AB)),
                    ),
                  ],
                  const SizedBox(height: 28),
                  const Divider(color: Color(0xFF364044), height: 1),
                  const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.offline_bolt_outlined, color: mint),
                    title: Text('Offline detection'),
                    subtitle: Text(
                      'EfficientDet-Lite0 baseline',
                      style: TextStyle(color: muted),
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
        ),
      )),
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
  const _LiveDetectionPage({required this.onHome});
  final VoidCallback onHome;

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
            child: Icon(Icons.center_focus_strong, size: 56, color: Color(0xFF51E3BA)),
          ),
        ),
      ),
      const SizedBox(height: 16),
      const Text('Live camera detection is not available yet.'),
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
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Assessment deleted.')),
        );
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
      final assessment = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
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
              subtitle: Text('Save a result from Image Analysis to find it here.'),
            ),
          )
        else
          for (final file in snapshot.data!)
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
  final files = await directory.list().where((entry) =>
      entry is File && entry.path.endsWith('.json')).cast<File>().toList();
  return files..sort((a, b) => b.path.compareTo(a.path));
}

class _ResearchLabPage extends StatefulWidget {
  const _ResearchLabPage();

  @override
  State<_ResearchLabPage> createState() => _ResearchLabPageState();
}

class _ResearchLabPageState extends State<_ResearchLabPage> {
  static const _channel = MethodChannel('rescue_vision/detector');
  Map<Object?, Object?>? _results;
  String? _error;
  bool _running = false;

  Future<void> _runBenchmark() async {
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final result = await _channel.invokeMapMethod<Object?, Object?>('benchmarkPhoto');
      if (mounted && result != null) setState(() => _results = result);
    } on PlatformException catch (error) {
      if (mounted) setState(() => _error = error.message ?? 'Benchmark failed.');
    } on MissingPluginException {
      if (mounted) setState(() => _error = 'Device benchmarking requires Android.');
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  String _latency(String key) {
    final value = _results?[key] as num?;
    return value == null ? '—' : '${value.toStringAsFixed(1)} ms';
  }

  @override
  Widget build(BuildContext context) => _SectionPage(
    title: 'Research Lab',
    children: [
      const Card(
        child: ListTile(
          leading: Icon(Icons.memory_outlined),
          title: Text('EfficientDet-Lite0'),
          subtitle: Text('Bundled baseline · CPU'),
        ),
      ),
      const SizedBox(height: 24),
      Text('Device benchmark', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text('Choose one local photo for 10 warm-up runs and 50 timed runs.'),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: _running ? null : _runBenchmark,
        icon: const Icon(Icons.speed),
        label: Text(_running ? 'Benchmark in progress…' : 'Choose photo and run'),
      ),
      if (_running) const LinearProgressIndicator(semanticsLabel: 'Benchmark in progress'),
      if (_error case final error?) Text(error, style: TextStyle(
        color: Theme.of(context).colorScheme.error,
      )),
      const SizedBox(height: 12),
      Card(
        child: Column(
          children: [
            ListTile(title: const Text('Median latency'), trailing: Text(_latency('medianMs'))),
            const Divider(height: 1),
            ListTile(title: const Text('95th-percentile latency'), trailing: Text(_latency('p95Ms'))),
          ],
        ),
      ),
      if (_results case final result?) ...[
        const SizedBox(height: 8),
        Text('${result['device']} · Android ${result['android']}'),
        Text('${result['width']} × ${result['height']} decoded pixels'),
      ],
      const SizedBox(height: 8),
      const Text('Timing covers the detector call. Photo decoding and screen rendering are excluded.'),
    ],
  );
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
  late double _confidenceThreshold =
      (widget.result['confidenceThreshold'] as num?)?.toDouble() ??
      _minimumConfidence;
  bool _saving = false;

  bool _exporting = false;
  late int? _savedAt = widget.result['savedAt'] as int?;

  Future<void> _export({required bool csv}) async {
    setState(() => _exporting = true);
    try {
      final elapsed = _savedAt;
      final savedAt = elapsed == null
          ? null
          : DateTime.fromMicrosecondsSinceEpoch(elapsed, isUtc: true).toIso8601String();
      final model = widget.result['model'] as String? ?? 'EfficientDet-Lite0';
      final detections = (widget.result['detections'] as List)
          .cast<Map>()
          .where((item) => (item['score'] as num) + 0.0000001 >= _confidenceThreshold)
          .map((item) => Map<String, Object?>.from(item))
          .toList();
      final width = widget.result['width'];
      final height = widget.result['height'];
      final metadata = [savedAt, model, _confidenceThreshold, width, height];
      final rows = [
        ['saved_at_utc', 'model', 'minimum_confidence', 'image_width',
          'image_height', 'label', 'score', 'left', 'top', 'right', 'bottom'],
        if (detections.isEmpty) [...metadata, '', '', '', '', '', ''],
        for (final item in detections)
          [...metadata, item['label'], item['score'], item['left'],
            item['top'], item['right'], item['bottom']],
      ];
      final content = csv
          ? rows.map((row) => row.map(_csvCell).join(',')).join('\r\n') + '\r\n'
          : const JsonEncoder.withIndent('  ').convert({
              'savedAtUtc': savedAt,
              'model': model,
              'minimumConfidence': _confidenceThreshold,
              'imageWidth': width,
              'imageHeight': height,
              'boxCoordinates': 'normalized',
              'detections': detections,
            });
      const channel = MethodChannel('rescue_vision/detector');
      final exported = await channel.invokeMethod<bool>('exportAssessment', {
        'name': 'rescue-vision-${elapsed ?? DateTime.now().microsecondsSinceEpoch}.${csv ? 'csv' : 'json'}',
        'mime': csv ? 'text/csv' : 'application/json',
        'content': content,
      });
      if (mounted && exported == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Export saved.')),
        );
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

  String _csvCell(Object? value) {
    final escaped = (value?.toString() ?? '').replaceAll('"', '""');
    return '"$escaped"';
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final directory = await _assessmentDirectory();
      final timestamp = DateTime.now().microsecondsSinceEpoch;
      final path = '${directory.path}/$timestamp.json';
      final temporary = File('$path.tmp');
      try {
        await temporary.writeAsString(jsonEncode({
          'image': base64Encode(widget.result['image'] as Uint8List),
          'width': widget.result['width'],
          'height': widget.result['height'],
          'detections': (widget.result['detections'] as List)
              .map((item) => Map<String, Object?>.from(item as Map))
              .toList(),
          'model': 'EfficientDet-Lite0',
          'confidenceThreshold': _confidenceThreshold,
          'savedAt': timestamp,
        }), flush: true);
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
                const Text(
                  'EfficientDet-Lite0 baseline · On-device analysis',
                  style: TextStyle(color: muted),
                ),
                const SizedBox(height: 16),
                Text('Minimum confidence: ${(_confidenceThreshold * 100).round()}%'),
                if (!widget.saved)
                  Slider(
                    value: _confidenceThreshold,
                    min: _minimumConfidence,
                    max: 1,
                    divisions: 13,
                    label: '${(_confidenceThreshold * 100).round()}%',
                    onChanged: _saved || _saving
                        ? null
                        : (value) => setState(() => _confidenceThreshold = value),
                  ),
                const SizedBox(height: 8),
                _AnalysisResult(result: {
                  ...widget.result,
                  'detections': (widget.result['detections'] as List)
                      .cast<Map>()
                      .where((detection) =>
                          (detection['score'] as num) + 0.0000001 >= _confidenceThreshold)
                      .toList(),
                }),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _saved || _saving ? null : _save,
                  icon: Icon(_saved ? Icons.check : Icons.save_outlined),
                  label: Text(_saved ? 'Assessment saved' : _saving ? 'Saving…' : 'Save assessment'),
                ),
                if (_saved) ...[
                  const SizedBox(height: 8),
                  const Text('Exports include detections and settings.'),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: _exporting ? null : () => _export(csv: false),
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
  const _AnalysisResult({required this.result});

  final Map<Object?, Object?> result;

  @override
  Widget build(BuildContext context) {
    final detections = (result['detections'] as List).cast<Map>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: (result['width'] as int) / (result['height'] as int),
          child: LayoutBuilder(
            builder: (context, constraints) => Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(result['image'] as Uint8List, fit: BoxFit.fill),
                for (final detection in detections)
                  Positioned.fromRect(
                    rect: Rect.fromLTRB(
                      (detection['left'] as double) * constraints.maxWidth,
                      (detection['top'] as double) * constraints.maxHeight,
                      (detection['right'] as double) * constraints.maxWidth,
                      (detection['bottom'] as double) * constraints.maxHeight,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Colors.lightGreenAccent,
                          width: 2,
                        ),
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
        ),
        const SizedBox(height: 20),
        Text('Detections (${detections.length})',
            style: Theme.of(context).textTheme.titleLarge),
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

  String _label(Map detection) =>
      '${detection['label']} ${_confidence(detection)}';

  String _confidence(Map detection) =>
      '${((detection['score'] as num) * 100).toStringAsFixed(0)}%';
}
