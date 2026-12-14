import 'dart:typed_data';

import 'scan_image.dart';

/// Returns the Rec. 601 luminance of every pixel of [image].
Uint8List grayscale(ScanImage image) {
  final result = Uint8List(image.width * image.height);
  final pixels = image.pixels;
  for (var i = 0, p = 0; i < result.length; i++, p += 4) {
    result[i] = (0.299 * pixels[p] + 0.587 * pixels[p + 1] + 0.114 * pixels[p + 2]).round();
  }
  return result;
}

/// Separable box blur of a single-channel image with edge clamping.
Uint8List boxBlur(Uint8List source, int width, int height, int radius) {
  if (radius <= 0) return Uint8List.fromList(source);

  final window = radius * 2 + 1;
  final horizontal = Uint8List(width * height);

  for (var y = 0; y < height; y++) {
    final row = y * width;
    var sum = 0;
    for (var x = -radius; x <= radius; x++) {
      sum += source[row + x.clamp(0, width - 1)];
    }
    for (var x = 0; x < width; x++) {
      horizontal[row + x] = sum ~/ window;
      final outX = x - radius;
      final inX = x + radius + 1;
      sum += source[row + inX.clamp(0, width - 1)] -
          source[row + outX.clamp(0, width - 1)];
    }
  }

  final result = Uint8List(width * height);
  for (var x = 0; x < width; x++) {
    var sum = 0;
    for (var y = -radius; y <= radius; y++) {
      sum += horizontal[y.clamp(0, height - 1) * width + x];
    }
    for (var y = 0; y < height; y++) {
      result[y * width + x] = sum ~/ window;
      final outY = y - radius;
      final inY = y + radius + 1;
      sum += horizontal[inY.clamp(0, height - 1) * width + x] -
          horizontal[outY.clamp(0, height - 1) * width + x];
    }
  }
  return result;
}

/// Otsu's threshold for a single-channel image.
///
/// Returns the value that splits the histogram into the two classes with the
/// largest between-class variance.
int otsuThreshold(Uint8List gray) {
  final histogram = List<int>.filled(256, 0);
  for (final value in gray) {
    histogram[value]++;
  }

  final total = gray.length;
  var totalSum = 0.0;
  for (var i = 0; i < 256; i++) {
    totalSum += i * histogram[i];
  }

  var backgroundWeight = 0;
  var backgroundSum = 0.0;
  var bestVariance = -1.0;
  var threshold = 0;

  for (var t = 0; t < 256; t++) {
    backgroundWeight += histogram[t];
    if (backgroundWeight == 0) continue;
    final foregroundWeight = total - backgroundWeight;
    if (foregroundWeight == 0) break;

    backgroundSum += t * histogram[t];
    final backgroundMean = backgroundSum / backgroundWeight;
    final foregroundMean = (totalSum - backgroundSum) / foregroundWeight;
    final between = backgroundWeight *
        foregroundWeight *
        (backgroundMean - foregroundMean) *
        (backgroundMean - foregroundMean);
    if (between > bestVariance) {
      bestVariance = between;
      threshold = t;
    }
  }
  return threshold;
}

/// Returns a binary mask of [source]: 1 where the pixel is above [threshold],
/// 0 otherwise.
Uint8List brightMask(Uint8List source, int threshold) {
  final mask = Uint8List(source.length);
  for (var i = 0; i < source.length; i++) {
    mask[i] = source[i] > threshold ? 1 : 0;
  }
  return mask;
}
