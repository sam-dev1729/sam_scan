import 'dart:math' as math;
import 'dart:typed_data';

import 'geometry.dart';
import 'scan_image.dart';

/// Warps the document described by [quad] in [source] into a flat rectangle.
///
/// The output keeps the aspect ratio of the quad. When its longest side exceeds
/// [maxDimension] it is scaled down to that limit.
ScanImage warpPerspective(
  ScanImage source,
  DocumentQuad quad, {
  int maxDimension = 2000,
}) {
  var outputWidth = math.max(
    quad.topLeft.distanceTo(quad.topRight),
    quad.bottomLeft.distanceTo(quad.bottomRight),
  );
  var outputHeight = math.max(
    quad.topLeft.distanceTo(quad.bottomLeft),
    quad.topRight.distanceTo(quad.bottomRight),
  );
  outputWidth = math.max(1, outputWidth);
  outputHeight = math.max(1, outputHeight);

  final longest = math.max(outputWidth, outputHeight);
  if (longest > maxDimension) {
    final factor = maxDimension / longest;
    outputWidth *= factor;
    outputHeight *= factor;
  }

  final width = math.max(1, outputWidth.round());
  final height = math.max(1, outputHeight.round());

  // Maps output pixels (u, v) to source pixels (x, y).
  final homography = _homographyToQuad(width, height, quad);
  if (homography == null) {
    // Degenerate quad: fall back to copying the image as-is.
    return source.clone();
  }

  final output = Uint8List(width * height * 4);
  for (var v = 0; v < height; v++) {
    for (var u = 0; u < width; u++) {
      final denominator = homography[6] * (u + 0.5) + homography[7] * (v + 0.5) + 1;
      final x = (homography[0] * (u + 0.5) + homography[1] * (v + 0.5) + homography[2]) / denominator;
      final y = (homography[3] * (u + 0.5) + homography[4] * (v + 0.5) + homography[5]) / denominator;
      _sampleBilinear(source, x, y, output, (v * width + u) * 4);
    }
  }

  return ScanImage(width: width, height: height, pixels: output);
}

/// Solves the homography that maps the corners of a [width] x [height]
/// rectangle to [quad].
///
/// Returns the eight coefficients `[a, b, c, d, e, f, g, h]` in row-major order
/// with the bottom-right element fixed to one, or `null` for a degenerate
/// quad.
List<double>? _homographyToQuad(int width, int height, DocumentQuad quad) {
  final source = <List<double>>[
    [0, 0],
    [width.toDouble(), 0],
    [width.toDouble(), height.toDouble()],
    [0, height.toDouble()],
  ];
  final destination = <List<double>>[
    [quad.topLeft.x, quad.topLeft.y],
    [quad.topRight.x, quad.topRight.y],
    [quad.bottomRight.x, quad.bottomRight.y],
    [quad.bottomLeft.x, quad.bottomLeft.y],
  ];

  final matrix = List.generate(8, (_) => List<double>.filled(9, 0));
  for (var i = 0; i < 4; i++) {
    final u = source[i][0];
    final v = source[i][1];
    final x = destination[i][0];
    final y = destination[i][1];

    matrix[i * 2]
      ..[0] = u
      ..[1] = v
      ..[2] = 1
      ..[6] = -u * x
      ..[7] = -v * x
      ..[8] = x;
    matrix[i * 2 + 1]
      ..[3] = u
      ..[4] = v
      ..[5] = 1
      ..[6] = -u * y
      ..[7] = -v * y
      ..[8] = y;
  }

  for (var column = 0; column < 8; column++) {
    var pivotRow = column;
    var pivotValue = matrix[column][column].abs();
    for (var row = column + 1; row < 8; row++) {
      final value = matrix[row][column].abs();
      if (value > pivotValue) {
        pivotValue = value;
        pivotRow = row;
      }
    }
    if (pivotValue < 1e-12) return null;
    if (pivotRow != column) {
      final temp = matrix[column];
      matrix[column] = matrix[pivotRow];
      matrix[pivotRow] = temp;
    }

    final pivot = matrix[column][column];
    for (var j = column; j < 9; j++) {
      matrix[column][j] /= pivot;
    }
    for (var row = 0; row < 8; row++) {
      if (row == column) continue;
      final factor = matrix[row][column];
      if (factor == 0) continue;
      for (var j = column; j < 9; j++) {
        matrix[row][j] -= factor * matrix[column][j];
      }
    }
  }

  return [for (var i = 0; i < 8; i++) matrix[i][8]];
}

/// Samples [source] at the fractional point ([x], [y]) and writes the result
/// to [output] at [offset].
void _sampleBilinear(
  ScanImage source,
  double x,
  double y,
  Uint8List output,
  int offset,
) {
  final clampedX = x.clamp(0.0, source.width - 1.0);
  final clampedY = y.clamp(0.0, source.height - 1.0);
  final x0 = clampedX.floor();
  final y0 = clampedY.floor();
  final x1 = math.min(x0 + 1, source.width - 1);
  final y1 = math.min(y0 + 1, source.height - 1);
  final fx = clampedX - x0;
  final fy = clampedY - y0;

  final i00 = (y0 * source.width + x0) * 4;
  final i10 = (y0 * source.width + x1) * 4;
  final i01 = (y1 * source.width + x0) * 4;
  final i11 = (y1 * source.width + x1) * 4;
  final pixels = source.pixels;
  final w00 = (1 - fx) * (1 - fy);
  final w10 = fx * (1 - fy);
  final w01 = (1 - fx) * fy;
  final w11 = fx * fy;

  for (var channel = 0; channel < 3; channel++) {
    final value = pixels[i00 + channel] * w00 +
        pixels[i10 + channel] * w10 +
        pixels[i01 + channel] * w01 +
        pixels[i11 + channel] * w11;
    output[offset + channel] = value.round().clamp(0, 255);
  }
  output[offset + 3] = 255;
}
