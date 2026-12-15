import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sam_scan/sam_scan.dart';

void main() => runApp(const ExampleApp());

/// Minimal demo: runs the bundled sample photo through the scanner.
class ExampleApp extends StatelessWidget {
  /// Creates the demo application.
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'sam_scan example',
      theme: ThemeData(colorSchemeSeed: Colors.teal),
      home: const ScannerPage(),
    );
  }
}

/// Shows the input photo and the scanned result, with a filter picker.
class ScannerPage extends StatefulWidget {
  /// Creates the scanner page.
  const ScannerPage({super.key});

  @override
  State<ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<ScannerPage> {
  Uint8List? _input;
  Uint8List? _output;
  ScanFilter _filter = ScanFilter.enhancedColor;
  bool _edgesDetected = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadSample();
  }

  Future<void> _loadSample() async {
    final data = await rootBundle.load('assets/sample.jpg');
    if (!mounted) return;
    setState(() => _input = data.buffer.asUint8List());
    await _process();
  }

  /// Picks a photo with the system picker or the camera and scans it.
  Future<void> _pick(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(source: source);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _input = bytes;
        _output = null;
      });
      await _process();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not pick the photo: $error')),
      );
    }
  }

  Future<void> _process() async {
    final input = _input;
    if (input == null) return;
    setState(() => _busy = true);
    try {
      const scanner = DocumentScanner();
      final result = await scanner.processBytes(input, filter: _filter);
      final encoded = await scanner.encodeImage(result.image, filter: _filter);
      if (!mounted) return;
      setState(() {
        _output = encoded;
        _edgesDetected = result.edgesDetected;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _label(ScanFilter filter) {
    switch (filter) {
      case ScanFilter.enhancedColor:
        return 'Colour';
      case ScanFilter.grayscale:
        return 'Grayscale';
      case ScanFilter.blackWhite:
        return 'Black & white';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('sam_scan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Gallery'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('Camera'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final filter in ScanFilter.values)
                ChoiceChip(
                  label: Text(_label(filter)),
                  selected: _filter == filter,
                  onSelected: (_) {
                    setState(() => _filter = filter);
                    _process();
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_busy) const LinearProgressIndicator(),
          if (!_busy && _output != null)
            Text(_edgesDetected
                ? 'Page detected and flattened.'
                : 'No page found; the whole photo was used.'),
          const SizedBox(height: 16),
          _Preview(title: 'Input', bytes: _input),
          const SizedBox(height: 16),
          _Preview(title: 'Output', bytes: _output),
          if (!_busy && _output != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Output size: ${(_output!.length / 1024).toStringAsFixed(1)} KB',
              ),
            ),
        ],
      ),
    );
  }
}

/// One titled image box.
class _Preview extends StatelessWidget {
  const _Preview({required this.title, required this.bytes});

  final String title;
  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (bytes == null)
          const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(bytes!, fit: BoxFit.contain),
          ),
      ],
    );
  }
}
