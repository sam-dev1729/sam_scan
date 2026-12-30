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

  // When the page is strongly reduced, box-filter the source first so the
  // bicubic kernel below does not alias thin lines away.
  var working = source;
  var workingQuad = quad;
  var shrink = math.sqrt(quad.area / (width * height));
  while (shrink > 1.6 && working.width >= 2 && working.height >= 2) {
    working = _halve(working);
    workingQuad = DocumentQuad(
      ScanPoint(workingQuad.topLeft.x / 2, workingQuad.topLeft.y / 2),
      ScanPoint(workingQuad.topRight.x / 2, workingQuad.topRight.y / 2),
      ScanPoint(workingQuad.bottomRight.x / 2, workingQuad.bottomRight.y / 2),
      ScanPoint(workingQuad.bottomLeft.x / 2, workingQuad.bottomLeft.y / 2),
    );
    shrink /= 2;
  }

  // Maps output pixels (u, v) to source pixels (x, y).
  final homography = _homographyToQuad(width, height, workingQuad);
  if (homography == null) {
    // Degenerate quad: fall back to copying the image as-is.
    return source.clone();
  }

  final output = Uint8List(width * height * 4);
  final weightsX = Float64List(4);
  final weightsY = Float64List(4);
  for (var v = 0; v < height; v++) {
    for (var u = 0; u < width; u++) {
      final denominator = homography[6] * (u + 0.5) + homography[7] * (v + 0.5) + 1;
      final x = (homography[0] * (u + 0.5) + homography[1] * (v + 0.5) + homography[2]) / denominator;
      final y = (homography[3] * (u + 0.5) + homography[4] * (v + 0.5) + homography[5]) / denominator;
      // Quad corners use pixel-centre coordinates (index + 0.5); the filter
      // works on pixel indices, hence the half-pixel shift.
      _sampleBicubic(
        working,
        x - 0.5,
        y - 0.5,
        output,
        (v * width + u) * 4,
        weightsX,
        weightsY,
      );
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

/// Samples [source] at the fractional point ([x], [y]) with a Catmull-Rom
/// bicubic filter and writes the result to [output] at [offset].
///
/// Bicubic keeps edges and text crisper than bilinear interpolation, in
/// particular after a perspective warp or a resize.
void _sampleBicubic(
  ScanImage source,
  double x,
  double y,
  Uint8List output,
  int offset,
  Float64List weightsX,
  Float64List weightsY,
) {
  final width = source.width;
  final height = source.height;
  final baseX = x.floor();
  final baseY = y.floor();
  final fx = x - baseX;
  final fy = y - baseY;

  for (var i = 0; i < 4; i++) {
    weightsX[i] = _cubicWeight(fx - (i - 1));
    weightsY[i] = _cubicWeight(fy - (i - 1));
  }

  final pixels = source.pixels;
  var red = 0.0;
  var green = 0.0;
  var blue = 0.0;
  for (var j = 0; j < 4; j++) {
    final sourceY = (baseY + j - 1).clamp(0, height - 1);
    final weightY = weightsY[j];
    final row = sourceY * width * 4;
    for (var i = 0; i < 4; i++) {
      final sourceX = (baseX + i - 1).clamp(0, width - 1);
      final p = row + sourceX * 4;
      final weight = weightY * weightsX[i];
      red += pixels[p] * weight;
      green += pixels[p + 1] * weight;
      blue += pixels[p + 2] * weight;
    }
  }

  output[offset] = red.round().clamp(0, 255);
  output[offset + 1] = green.round().clamp(0, 255);
  output[offset + 2] = blue.round().clamp(0, 255);
  output[offset + 3] = 255;
}

/// Catmull-Rom cubic kernel.
double _cubicWeight(double t) {
  final a = t.abs();
  if (a <= 1) {
    return (1.5 * a - 2.5) * a * a + 1;
  }
  if (a < 2) {
    return ((-0.5 * a + 2.5) * a - 4) * a + 2;
  }
  return 0;
}

/// Box-filters [source] to half its size, averaging each 2x2 block.
ScanImage _halve(ScanImage source) {
  final width = (source.width + 1) ~/ 2;
  final height = (source.height + 1) ~/ 2;
  final pixels = Uint8List(width * height * 4);
  final sourcePixels = source.pixels;
  final sourceWidth = source.width;
  final sourceHeight = source.height;

  for (var y = 0; y < height; y++) {
    final y0 = y * 2;
    final y1 = math.min(y0 + 1, sourceHeight - 1);
    for (var x = 0; x < width; x++) {
      final x0 = x * 2;
      final x1 = math.min(x0 + 1, sourceWidth - 1);
      final i00 = (y0 * sourceWidth + x0) * 4;
      final i10 = (y0 * sourceWidth + x1) * 4;
      final i01 = (y1 * sourceWidth + x0) * 4;
      final i11 = (y1 * sourceWidth + x1) * 4;
      final o = (y * width + x) * 4;
      for (var c = 0; c < 4; c++) {
        final sum = sourcePixels[i00 + c] +
            sourcePixels[i10 + c] +
            sourcePixels[i01 + c] +
            sourcePixels[i11 + c];
        pixels[o + c] = (sum / 4).round().clamp(0, 255);
      }
    }
  }
  return ScanImage(width: width, height: height, pixels: pixels);
}
