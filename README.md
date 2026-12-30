# sam_scan

Dependency-free document scanning for Flutter: detects the page in a photo,
flattens its perspective, removes shadows and improves the image.

No Google services, no native libraries, no third-party packages. The whole
pipeline runs on plain RGBA buffers in Dart; only decoding and PNG encoding go
through `dart:ui`, which ships with every Flutter engine. JPEG output is
produced by a small encoder written in pure Dart.

## What it does

1. **Detect** the document area in a photo.
2. **Flatten** the perspective into a straight page using bicubic
   (Catmull-Rom) sampling; strongly reduced outputs are box-prefiltered to
   avoid aliasing thin text away.
3. **Enhance** the page: removes uneven lighting and shadows, stretches
   contrast, and offers three looks â€” enhanced colour, grayscale and
   black-and-white for text. Black-and-white uses Sauvola's adaptive local
   threshold, colour removes colour casts per channel, and sharpening only
   touches real edges so flat areas do not gain noise.
4. **Encode** a compact result: JPEG out of the box, PNG when losslessness is
   the better trade-off.

If no convincing page is found, the whole photo is used and the contrast step
still runs. The result reports `edgesDetected: false` so the UI can offer manual
corner adjustment.

## Install

```yaml
dependencies:
  sam_scan: ^0.3.0
```

## Quick start

```dart
import 'package:sam_scan/sam_scan.dart';

final scanner = const DocumentScanner();

// One call does detect + flatten + enhance + encode.
final bytes = await scanner.processToBytes(photoBytes);
// `bytes` is a JPEG by default.
```

### Picking a photo from the gallery or the camera

The package does not depend on any picker. Use whichever picker your app
already has (for example `image_picker`), then hand the bytes to the scanner:

```dart
import 'package:image_picker/image_picker.dart';

final picked = await ImagePicker().pickImage(source: ImageSource.camera);
if (picked != null) {
  final photoBytes = await picked.readAsBytes();

  final scanner = const DocumentScanner(
    maxOutputDimension: 2000,
    defaultFilter: ScanFilter.enhancedColor,
  );
  final bytes = await scanner.processToBytes(photoBytes);
  // Upload `bytes` to your backend.
}
```

The same call works for a photo from the gallery; the scanner treats both the
same way. The pixel work and JPEG encoding run on a background isolate through
Flutter's `compute`, so a large photo does not freeze the UI (on the web, where
isolates do not exist, it runs on the main isolate).

### Output format and size

`processToBytes` uses `ScanOutputFormat.auto` by default:

- `enhancedColor` and `grayscale` â†’ **JPEG** (quality 85 by default).
- `blackWhite` â†’ **PNG**, because a binary page compresses far better
  losslessly.

```dart
// Lossless PNG:
final png = await scanner.processToBytes(
  photoBytes,
  format: ScanOutputFormat.png,
);

// Smaller or larger JPEG:
final small = await scanner.processToBytes(photoBytes, quality: 75);

// Text page, auto picks PNG:
final text = await scanner.processToBytes(
  photoBytes,
  filter: ScanFilter.blackWhite,
);
```

On a 900x1200 sample page the scan is about 253 KB as PNG and about 82 KB as
JPEG at quality 85 (~42 dB PSNR). A black-and-white scan is about 8 KB as PNG.

### Step by step (for a preview or corner editor)

```dart
final source = await decodeScanImage(photoBytes);
final result = scanner.processImage(source);
final bytes = await scanner.encodeImage(result.image, filter: ScanFilter.enhancedColor);

// The user dragged the corners: pass them in to skip detection.
const manual = DocumentQuad(
  ScanPoint(60, 40),
  ScanPoint(240, 40),
  ScanPoint(240, 180),
  ScanPoint(60, 180),
);
final adjusted = scanner.processImage(source, manualQuad: manual);
```

## API

| Type | Purpose |
| --- | --- |
| `DocumentScanner` | Entry point: `processImage`, `processBytes`, `processToBytes`, `encodeImage`, `processToPng` |
| `ScanResult` | Output image, detected quad and `edgesDetected` flag |
| `ScanFilter` | `enhancedColor`, `grayscale`, `blackWhite` |
| `ScanOutputFormat` | `auto`, `png`, `jpeg` |
| `DocumentQuad` / `ScanPoint` | Document corners, in image coordinates |
| `ScanImage` | Raw RGBA buffer used by the core |
| `decodeScanImage` / `encodePng` / `encodeJpeg` | Codec helpers |

## Limitations

- Detection assumes a bright page on a darker background, which covers the
  usual photo of a lab report. Complex scenes need manual corners.
- Very large photos are scaled down to `maxOutputDimension` before processing.
- The JPEG encoder is baseline (no progressive mode, no restart markers); it
  is interoperable, which is all a scanner needs.

## Example

A small runnable example with a bundled sample photo lives in
[`example/`](example/).

## License

MIT â€” see [LICENSE](LICENSE).
