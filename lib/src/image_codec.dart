import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'scan_image.dart';

/// Decodes encoded image bytes (JPEG, PNG, WebP, ...) into a [ScanImage].
Future<ScanImage> decodeScanImage(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    final image = frame.image;
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null) {
        throw StateError('Could not read the decoded pixels.');
      }
      return ScanImage(
        width: image.width,
        height: image.height,
        pixels: Uint8List.fromList(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        ),
      );
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

/// Encodes [image] as a PNG.
///
/// PNG is the only format the Flutter engine can encode without a third-party
/// codec, so this is the output format of the package.
Future<Uint8List> encodePng(ScanImage image) async {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    image.pixels,
    image.width,
    image.height,
    ui.PixelFormat.rgba8888,
    completer.complete,
  );
  final decoded = await completer.future;
  try {
    final data = await decoded.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) {
      throw StateError('Could not encode the PNG.');
    }
    return Uint8List.fromList(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  } finally {
    decoded.dispose();
  }
}
