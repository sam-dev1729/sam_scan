import 'dart:math' as math;
import 'dart:typed_data';

import 'filters.dart';
import 'scan_image.dart';

/// The look applied to a scanned page.
enum ScanFilter {
  /// Keeps colour but evens out lighting and improves contrast.
  enhancedColor,
  /// Converts the page to a clean grayscale.
  grayscale,
  /// Produces a high-contrast black-and-white scan, best for text.
  blackWhite,
}

/// Improves the readability of a flat page image.
///
/// First removes uneven lighting (shadows and gradients) by dividing the image
/// by an estimate of the background brightness, then stretches the contrast and
/// applies the requested [filter].
ScanImage enhanceImage(ScanImage input, ScanFilter filter) {
  final width = input.width;
  final height = input.height;
  final luminance = grayscale(input);

  // Estimate the illumination with a large blur of the luminance.
  final radius = math.max(8, (math.min(width, height) / 12).round());
  final background = boxBlur(luminance, width, height, radius);

  final normalized = Uint8List(width * height);
  for (var i = 0; i < normalized.length; i++) {
    final scale = 255 / math.max(1, background[i]);
    normalized[i] = (luminance[i] * scale).round().clamp(0, 255);
  }

  final levels = _percentileLevels(normalized);

  switch (filter) {
    case ScanFilter.grayscale:
      return _grayscalePage(input, normalized, levels);
    case ScanFilter.blackWhite:
      return _blackWhitePage(input, normalized, levels);
    case ScanFilter.enhancedColor:
      return _enhancedColorPage(input, background, levels);
  }
}

/// Builds the grayscale output.
ScanImage _grayscalePage(
  ScanImage input,
  Uint8List normalized,
  List<int> levels,
) {
  final pixels = Uint8List(input.width * input.height * 4);
  for (var i = 0, p = 0; i < normalized.length; i++, p += 4) {
    final gray = _stretch(normalized[i], levels[0], levels[1]);
    pixels[p] = gray;
    pixels[p + 1] = gray;
    pixels[p + 2] = gray;
    pixels[p + 3] = 255;
  }
  return ScanImage(width: input.width, height: input.height, pixels: pixels);
}

/// Builds the adaptive black-and-white output.
ScanImage _blackWhitePage(
  ScanImage input,
  Uint8List normalized,
  List<int> levels,
) {
  final width = input.width;
  final height = input.height;
  final stretched = Uint8List(width * height);
  for (var i = 0; i < stretched.length; i++) {
    stretched[i] = _stretch(normalized[i], levels[0], levels[1]);
  }

  final localRadius = math.max(6, (math.min(width, height) / 24).round());
  final localMean = boxBlur(stretched, width, height, localRadius);

  final pixels = Uint8List(width * height * 4);
  for (var i = 0, p = 0; i < stretched.length; i++, p += 4) {
    // A pixel is ink when it is clearly darker than its neighbourhood.
    final isInk = stretched[i] < localMean[i] * 0.85;
    final value = isInk ? 0 : 255;
    pixels[p] = value;
    pixels[p + 1] = value;
    pixels[p + 2] = value;
    pixels[p + 3] = 255;
  }
  return ScanImage(width: width, height: height, pixels: pixels);
}

/// Builds the colour output: lighting removed, contrast stretched, slightly
/// saturated and sharpened.
ScanImage _enhancedColorPage(
  ScanImage input,
  Uint8List background,
  List<int> levels,
) {
  final width = input.width;
  final height = input.height;
  final source = input.pixels;
  final pixels = Uint8List(width * height * 4);

  for (var i = 0, p = 0; i < background.length; i++, p += 4) {
    final scale = 255 / math.max(1, background[i]);
    pixels[p] = (source[p] * scale).round().clamp(0, 255);
    pixels[p + 1] = (source[p + 1] * scale).round().clamp(0, 255);
    pixels[p + 2] = (source[p + 2] * scale).round().clamp(0, 255);
    pixels[p + 3] = 255;
  }

  // Per-channel contrast stretch.
  final channelLevels = [
    _percentileLevels(_channel(pixels, 0)),
    _percentileLevels(_channel(pixels, 1)),
    _percentileLevels(_channel(pixels, 2)),
  ];
  for (var p = 0; p < pixels.length; p += 4) {
    for (var c = 0; c < 3; c++) {
      pixels[p + c] = _stretch(
        pixels[p + c],
        channelLevels[c][0],
        channelLevels[c][1],
      );
    }
  }

  _boostSaturation(pixels);

  final image = ScanImage(width: width, height: height, pixels: pixels);
  return _unsharp(image, amount: 0.4);
}

/// Extracts one colour channel of [pixels].
Uint8List _channel(Uint8List pixels, int channel) {
  final result = Uint8List(pixels.length ~/ 4);
  for (var i = 0, p = 0; i < result.length; i++, p += 4) {
    result[i] = pixels[p + channel];
  }
  return result;
}

/// Boosts saturation in place by pushing channels away from their luminance.
void _boostSaturation(Uint8List pixels, {double factor = 1.15}) {
  for (var p = 0; p < pixels.length; p += 4) {
    final gray = 0.299 * pixels[p] + 0.587 * pixels[p + 1] + 0.114 * pixels[p + 2];
    for (var c = 0; c < 3; c++) {
      pixels[p + c] = (gray + (pixels[p + c] - gray) * factor).round().clamp(0, 255);
    }
  }
}

/// Unsharp-mask sharpening.
ScanImage _unsharp(ScanImage input, {double amount = 0.4}) {
  final width = input.width;
  final height = input.height;
  final luminance = grayscale(input);
  final blurred = boxBlur(luminance, width, height, 1);
  final source = input.pixels;
  final pixels = Uint8List(source.length);

  for (var i = 0, p = 0; i < luminance.length; i++, p += 4) {
    final delta = ((luminance[i] - blurred[i]) * amount).round();
    pixels[p] = (source[p] + delta).clamp(0, 255);
    pixels[p + 1] = (source[p + 1] + delta).clamp(0, 255);
    pixels[p + 2] = (source[p + 2] + delta).clamp(0, 255);
    pixels[p + 3] = 255;
  }
  return ScanImage(width: width, height: height, pixels: pixels);
}

/// Finds the low and high values that should become black and white.
List<int> _percentileLevels(Uint8List gray) {
  final histogram = List<int>.filled(256, 0);
  for (final value in gray) {
    histogram[value]++;
  }
  final total = gray.length;
  final lowTarget = (total * 0.01).floor();
  final highTarget = (total * 0.99).ceil();

  var low = 0;
  var high = 255;
  var cumulative = 0;
  for (var i = 0; i < 256; i++) {
    cumulative += histogram[i];
    if (cumulative >= lowTarget) {
      low = i;
      break;
    }
  }
  cumulative = 0;
  for (var i = 0; i < 256; i++) {
    cumulative += histogram[i];
    if (cumulative >= highTarget) {
      high = i;
      break;
    }
  }
  if (high <= low + 8) return [0, 255];
  return [low, high];
}

/// Linearly stretches [value] from the [low]..[high] range to 0..255.
int _stretch(int value, int low, int high) {
  if (value <= low) return 0;
  if (value >= high) return 255;
  return ((value - low) * 255 / (high - low)).round();
}
