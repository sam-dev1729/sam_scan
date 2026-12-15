import 'dart:math' as math;
import 'dart:typed_data';

import 'scan_image.dart';

/// Encodes [image] as a baseline (sequential, Huffman-coded) JPEG.
///
/// [quality] ranges from 1 to 100 and follows the well-known libjpeg scale:
/// 100 keeps almost every detail, values around 80-85 look clean for documents
/// while producing files several times smaller than PNG. Chroma is subsampled
/// 2x2 (4:2:0), which is the usual choice for photos and text pages alike.
///
/// The encoder is written in pure Dart, so it adds no dependency and works on
/// every platform.
Uint8List encodeJpeg(ScanImage image, {int quality = 82}) {
  return _JpegEncoder(image, quality.clamp(1, 100)).encode();
}

const List<int> _luminanceQuant = [
  16, 11, 10, 16, 24, 40, 51, 61, //
  12, 12, 14, 19, 26, 58, 60, 55, //
  14, 13, 16, 24, 40, 57, 69, 56, //
  14, 17, 22, 29, 51, 87, 80, 62, //
  18, 22, 37, 56, 68, 109, 103, 77, //
  24, 35, 55, 64, 81, 104, 113, 92, //
  49, 64, 78, 87, 103, 121, 120, 101, //
  72, 92, 95, 98, 112, 100, 103, 99, //
];

const List<int> _chrominanceQuant = [
  17, 18, 24, 47, 99, 99, 99, 99, //
  18, 21, 26, 66, 99, 99, 99, 99, //
  24, 26, 56, 99, 99, 99, 99, 99, //
  47, 66, 99, 99, 99, 99, 99, 99, //
  99, 99, 99, 99, 99, 99, 99, 99, //
  99, 99, 99, 99, 99, 99, 99, 99, //
  99, 99, 99, 99, 99, 99, 99, 99, //
  99, 99, 99, 99, 99, 99, 99, 99, //
];

/// Natural block index for each position in zigzag order.
const List<int> _zigzag = [
  0, 1, 8, 16, 9, 2, 3, 10, //
  17, 24, 32, 25, 18, 11, 4, 5, //
  12, 19, 26, 33, 40, 48, 41, 34, //
  27, 20, 13, 6, 7, 14, 21, 28, //
  35, 42, 49, 56, 57, 50, 43, 36, //
  29, 22, 15, 23, 30, 37, 44, 51, //
  58, 59, 52, 45, 38, 31, 39, 46, //
  53, 60, 61, 54, 47, 55, 62, 63, //
];

// Standard Huffman tables from ITU-T T.81, Annex K.

const List<int> _dcLuminanceBits = [0, 1, 5, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0];
const List<int> _dcLuminanceValues = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];

const List<int> _dcChrominanceBits = [0, 3, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0];
const List<int> _dcChrominanceValues = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11];

const List<int> _acLuminanceBits = [0, 2, 1, 3, 3, 2, 4, 3, 5, 5, 4, 4, 0, 0, 1, 125];
const List<int> _acLuminanceValues = [
  0x01, 0x02, 0x03, 0x00, 0x04, 0x11, 0x05, 0x12, //
  0x21, 0x31, 0x41, 0x06, 0x13, 0x51, 0x61, 0x07, //
  0x22, 0x71, 0x14, 0x32, 0x81, 0x91, 0xa1, 0x08, //
  0x23, 0x42, 0xb1, 0xc1, 0x15, 0x52, 0xd1, 0xf0, //
  0x24, 0x33, 0x62, 0x72, 0x82, 0x09, 0x0a, 0x16, //
  0x17, 0x18, 0x19, 0x1a, 0x25, 0x26, 0x27, 0x28, //
  0x29, 0x2a, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39, //
  0x3a, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, 0x49, //
  0x4a, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, 0x59, //
  0x5a, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68, 0x69, //
  0x6a, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, 0x79, //
  0x7a, 0x83, 0x84, 0x85, 0x86, 0x87, 0x88, 0x89, //
  0x8a, 0x92, 0x93, 0x94, 0x95, 0x96, 0x97, 0x98, //
  0x99, 0x9a, 0xa2, 0xa3, 0xa4, 0xa5, 0xa6, 0xa7, //
  0xa8, 0xa9, 0xaa, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6, //
  0xb7, 0xb8, 0xb9, 0xba, 0xc2, 0xc3, 0xc4, 0xc5, //
  0xc6, 0xc7, 0xc8, 0xc9, 0xca, 0xd2, 0xd3, 0xd4, //
  0xd5, 0xd6, 0xd7, 0xd8, 0xd9, 0xda, 0xe1, 0xe2, //
  0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8, 0xe9, 0xea, //
  0xf1, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7, 0xf8, //
  0xf9, 0xfa, //
];

const List<int> _acChrominanceBits = [0, 2, 1, 2, 4, 4, 3, 4, 7, 5, 4, 4, 0, 1, 2, 119];
const List<int> _acChrominanceValues = [
  0x00, 0x01, 0x02, 0x03, 0x11, 0x04, 0x05, 0x21, //
  0x31, 0x06, 0x12, 0x41, 0x51, 0x07, 0x61, 0x71, //
  0x13, 0x22, 0x32, 0x81, 0x08, 0x14, 0x42, 0x91, //
  0xa1, 0xb1, 0xc1, 0x09, 0x23, 0x33, 0x52, 0xf0, //
  0x15, 0x62, 0x72, 0xd1, 0x0a, 0x16, 0x24, 0x34, //
  0xe1, 0x25, 0xf1, 0x17, 0x18, 0x19, 0x1a, 0x26, //
  0x27, 0x28, 0x29, 0x2a, 0x35, 0x36, 0x37, 0x38, //
  0x39, 0x3a, 0x43, 0x44, 0x45, 0x46, 0x47, 0x48, //
  0x49, 0x4a, 0x53, 0x54, 0x55, 0x56, 0x57, 0x58, //
  0x59, 0x5a, 0x63, 0x64, 0x65, 0x66, 0x67, 0x68, //
  0x69, 0x6a, 0x73, 0x74, 0x75, 0x76, 0x77, 0x78, //
  0x79, 0x7a, 0x82, 0x83, 0x84, 0x85, 0x86, 0x87, //
  0x88, 0x89, 0x8a, 0x92, 0x93, 0x94, 0x95, 0x96, //
  0x97, 0x98, 0x99, 0x9a, 0xa2, 0xa3, 0xa4, 0xa5, //
  0xa6, 0xa7, 0xa8, 0xa9, 0xaa, 0xb2, 0xb3, 0xb4, //
  0xb5, 0xb6, 0xb7, 0xb8, 0xb9, 0xba, 0xc2, 0xc3, //
  0xc4, 0xc5, 0xc6, 0xc7, 0xc8, 0xc9, 0xca, 0xd2, //
  0xd3, 0xd4, 0xd5, 0xd6, 0xd7, 0xd8, 0xd9, 0xda, //
  0xe2, 0xe3, 0xe4, 0xe5, 0xe6, 0xe7, 0xe8, 0xe9, //
  0xea, 0xf2, 0xf3, 0xf4, 0xf5, 0xf6, 0xf7, 0xf8, //
  0xf9, 0xfa, //
];

/// Cosine basis: `_dctBasis[u * 8 + x] = 0.5 * C(u) * cos((2x + 1) * u * pi / 16)`.
final List<double> _dctBasis = List<double>.generate(64, (index) {
  final u = index ~/ 8;
  final x = index % 8;
  final cu = u == 0 ? 1 / math.sqrt2 : 1.0;
  return 0.5 * cu * math.cos((2 * x + 1) * u * math.pi / 16);
});

class _JpegEncoder {
  _JpegEncoder(this.image, this.quality)
      : _luminanceTable = _scaleQuant(_luminanceQuant, quality),
        _chrominanceTable = _scaleQuant(_chrominanceQuant, quality);

  final ScanImage image;
  final int quality;
  final List<int> _luminanceTable;
  final List<int> _chrominanceTable;

  final _dcLuminance =
      _HuffmanTable(_dcLuminanceBits, _dcLuminanceValues);
  final _acLuminance =
      _HuffmanTable(_acLuminanceBits, _acLuminanceValues);
  final _dcChrominance =
      _HuffmanTable(_dcChrominanceBits, _dcChrominanceValues);
  final _acChrominance =
      _HuffmanTable(_acChrominanceBits, _acChrominanceValues);

  Uint8List encode() {
    final width = image.width;
    final height = image.height;
    final y = Uint8List(width * height);
    final cb = Uint8List(width * height);
    final cr = Uint8List(width * height);
    final pixels = image.pixels;
    for (var i = 0, p = 0; i < y.length; i++, p += 4) {
      final r = pixels[p];
      final g = pixels[p + 1];
      final b = pixels[p + 2];
      y[i] = (0.299 * r + 0.587 * g + 0.114 * b).round().clamp(0, 255);
      cb[i] = (-0.168736 * r - 0.331264 * g + 0.5 * b + 128).round().clamp(0, 255);
      cr[i] = (0.5 * r - 0.418688 * g - 0.081312 * b + 128).round().clamp(0, 255);
    }

    // 4:2:0 chroma: average each 2x2 block.
    final chromaWidth = (width + 1) ~/ 2;
    final chromaHeight = (height + 1) ~/ 2;
    final cbSub = Uint8List(chromaWidth * chromaHeight);
    final crSub = Uint8List(chromaWidth * chromaHeight);
    for (var cy = 0; cy < chromaHeight; cy++) {
      final y0 = cy * 2;
      final y1 = math.min(y0 + 1, height - 1);
      for (var cx = 0; cx < chromaWidth; cx++) {
        final x0 = cx * 2;
        final x1 = math.min(x0 + 1, width - 1);
        final i00 = y0 * width + x0;
        final i10 = y0 * width + x1;
        final i01 = y1 * width + x0;
        final i11 = y1 * width + x1;
        final index = cy * chromaWidth + cx;
        cbSub[index] = ((cb[i00] + cb[i10] + cb[i01] + cb[i11]) / 4).round();
        crSub[index] = ((cr[i00] + cr[i10] + cr[i01] + cr[i11]) / 4).round();
      }
    }

    final output = BytesBuilder(copy: false);
    _writeHeaders(output, width, height);

    final writer = _BitWriter(output);
    final block = Float64List(64);
    final transformed = Float64List(64);
    final quantized = Int32List(64);
    var dcY = 0;
    var dcCb = 0;
    var dcCr = 0;
    final mcuColumns = (width + 15) ~/ 16;
    final mcuRows = (height + 15) ~/ 16;

    for (var my = 0; my < mcuRows; my++) {
      for (var mx = 0; mx < mcuColumns; mx++) {
        for (var by = 0; by < 2; by++) {
          for (var bx = 0; bx < 2; bx++) {
            _loadBlock(y, width, height, mx * 16 + bx * 8, my * 16 + by * 8, block);
            dcY = _encodeBlock(block, transformed, quantized, _luminanceTable,
                dcY, _dcLuminance, _acLuminance, writer);
          }
        }
        _loadBlock(cbSub, chromaWidth, chromaHeight, mx * 8, my * 8, block);
        dcCb = _encodeBlock(block, transformed, quantized, _chrominanceTable,
            dcCb, _dcChrominance, _acChrominance, writer);
        _loadBlock(crSub, chromaWidth, chromaHeight, mx * 8, my * 8, block);
        dcCr = _encodeBlock(block, transformed, quantized, _chrominanceTable,
            dcCr, _dcChrominance, _acChrominance, writer);
      }
    }

    writer.flush();
    output.add([0xFF, 0xD9]);
    return output.toBytes();
  }

  /// Writes SOI, APP0, DQT, SOF0, DHT and SOS segments.
  void _writeHeaders(BytesBuilder out, int width, int height) {
    out.add([0xFF, 0xD8]); // SOI
    _segment(out, 0xE0, [
      0x4A, 0x46, 0x49, 0x46, 0x00, // "JFIF\0"
      0x01, 0x01, // version 1.1
      0x00, // density units
      0x00, 0x01, 0x00, 0x01, // 1x1 density
      0x00, 0x00, // no thumbnail
    ]);

    void writeDqt(int tableId, List<int> table) {
      final payload = <int>[tableId];
      for (final index in _zigzag) {
        payload.add(table[index]);
      }
      _segment(out, 0xDB, payload);
    }

    writeDqt(0, _luminanceTable);
    writeDqt(1, _chrominanceTable);

    _segment(out, 0xC0, [
      0x08, // precision
      (height >> 8) & 0xFF, height & 0xFF,
      (width >> 8) & 0xFF, width & 0xFF,
      0x03, // three components
      0x01, 0x22, 0x00, // Y, 2x2 sampling, quant table 0
      0x02, 0x11, 0x01, // Cb
      0x03, 0x11, 0x01, // Cr
    ]);

    void writeDht(int tableClassAndId, List<int> bits, List<int> values) {
      _segment(out, 0xC4, [tableClassAndId, ...bits, ...values]);
    }

    writeDht(0x00, _dcLuminanceBits, _dcLuminanceValues);
    writeDht(0x10, _acLuminanceBits, _acLuminanceValues);
    writeDht(0x01, _dcChrominanceBits, _dcChrominanceValues);
    writeDht(0x11, _acChrominanceBits, _acChrominanceValues);

    _segment(out, 0xDA, [
      0x03, // three components
      0x01, 0x00, // Y: DC table 0, AC table 0
      0x02, 0x11, // Cb: DC table 1, AC table 1
      0x03, 0x11, // Cr
      0x00, 0x3F, 0x00, // Ss, Se, Ah/Al
    ]);
  }

  void _segment(BytesBuilder out, int marker, List<int> payload) {
    out.addByte(0xFF);
    out.addByte(marker);
    final length = payload.length + 2;
    out.addByte((length >> 8) & 0xFF);
    out.addByte(length & 0xFF);
    out.add(payload);
  }

  /// Charges one 8x8 block and returns its quantized DC value.
  int _encodeBlock(
    Float64List block,
    Float64List transformed,
    Int32List quantized,
    List<int> quantTable,
    int previousDc,
    _HuffmanTable dcTable,
    _HuffmanTable acTable,
    _BitWriter writer,
  ) {
    _forwardDct(block, transformed);
    for (var k = 0; k < 64; k++) {
      final natural = _zigzag[k];
      final value = transformed[natural] / quantTable[natural];
      quantized[k] = value.round();
    }

    final dc = quantized[0];
    final dcDiff = dc - previousDc;
    final dcSize = _magnitudeBits(dcDiff);
    writer.writeBits(dcTable.code(dcSize), dcTable.length(dcSize));
    if (dcSize > 0) {
      writer.writeBits(_amplitudeBits(dcDiff, dcSize), dcSize);
    }

    var run = 0;
    for (var k = 1; k < 64; k++) {
      final value = quantized[k];
      if (value == 0) {
        run++;
        continue;
      }
      while (run > 15) {
        writer.writeBits(acTable.code(0xF0), acTable.length(0xF0));
        run -= 16;
      }
      final size = _magnitudeBits(value);
      final symbol = (run << 4) | size;
      writer.writeBits(acTable.code(symbol), acTable.length(symbol));
      writer.writeBits(_amplitudeBits(value, size), size);
      run = 0;
    }
    if (run > 0) {
      writer.writeBits(acTable.code(0x00), acTable.length(0x00));
    }
    return dc;
  }
}

/// Loads an 8x8 block with edge replication when the block goes past an edge.
void _loadBlock(
  Uint8List plane,
  int width,
  int height,
  int startX,
  int startY,
  Float64List block,
) {
  for (var y = 0; y < 8; y++) {
    final sourceY = (startY + y).clamp(0, height - 1);
    final row = sourceY * width;
    for (var x = 0; x < 8; x++) {
      final sourceX = (startX + x).clamp(0, width - 1);
      block[y * 8 + x] = plane[row + sourceX] - 128.0;
    }
  }
}

/// 2D forward DCT, separable: 8 row transforms then 8 column transforms.
void _forwardDct(Float64List block, Float64List output) {
  final temp = Float64List(64);
  for (var u = 0; u < 8; u++) {
    final basisRow = u * 8;
    for (var y = 0; y < 8; y++) {
      var sum = 0.0;
      final blockRow = y * 8;
      for (var x = 0; x < 8; x++) {
        sum += _dctBasis[basisRow + x] * block[blockRow + x];
      }
      temp[u * 8 + y] = sum;
    }
  }
  for (var v = 0; v < 8; v++) {
    final basisRow = v * 8;
    for (var u = 0; u < 8; u++) {
      var sum = 0.0;
      final tempRow = u * 8;
      for (var y = 0; y < 8; y++) {
        sum += _dctBasis[basisRow + y] * temp[tempRow + y];
      }
      // Natural JPEG order: row is the vertical frequency, column the
      // horizontal one, matching the zigzag and quantization tables.
      output[v * 8 + u] = sum;
    }
  }
}

/// Scales a quantization table for the libjpeg quality scale.
List<int> _scaleQuant(List<int> base, int quality) {
  final scale = quality < 50 ? 5000 ~/ quality : 200 - quality * 2;
  return [
    for (final value in base)
      ((value * scale + 50) ~/ 100).clamp(1, 255),
  ];
}

/// Number of bits needed to represent the magnitude of [value].
int _magnitudeBits(int value) {
  var magnitude = value < 0 ? -value : value;
  var bits = 0;
  while (magnitude > 0) {
    bits++;
    magnitude >>= 1;
  }
  return bits;
}

/// JPEG amplitude coding of [value] in [size] bits.
int _amplitudeBits(int value, int size) {
  if (value >= 0) return value;
  return value + ((1 << size) - 1);
}

/// A canonical Huffman table: symbol to (code, length).
class _HuffmanTable {
  _HuffmanTable(List<int> bits, List<int> values) {
    var code = 0;
    var index = 0;
    for (var length = 1; length <= 16; length++) {
      for (var i = 0; i < bits[length - 1]; i++) {
        final symbol = values[index++];
        _codes[symbol] = code;
        _lengths[symbol] = length;
        code++;
      }
      code <<= 1;
    }
  }

  final List<int> _codes = List<int>.filled(256, 0);
  final List<int> _lengths = List<int>.filled(256, 0);

  /// Code word for [symbol].
  int code(int symbol) => _codes[symbol];

  /// Bit length of the code word for [symbol].
  int length(int symbol) => _lengths[symbol];
}

/// Packs bits into JPEG's byte stream, stuffing 0xFF bytes.
class _BitWriter {
  _BitWriter(this._output);

  final BytesBuilder _output;
  int _buffer = 0;
  int _bitCount = 0;

  void writeBits(int value, int length) {
    if (length <= 0) return;
    _buffer = (_buffer << length) | (value & ((1 << length) - 1));
    _bitCount += length;
    while (_bitCount >= 8) {
      _bitCount -= 8;
      final byte = (_buffer >> _bitCount) & 0xFF;
      _output.addByte(byte);
      if (byte == 0xFF) _output.addByte(0x00);
    }
    _buffer &= _bitCount == 0 ? 0 : (1 << _bitCount) - 1;
  }

  /// Pads the last byte with one bits, as the format requires.
  void flush() {
    if (_bitCount > 0) {
      final pad = 8 - _bitCount;
      writeBits((1 << pad) - 1, pad);
    }
  }
}
