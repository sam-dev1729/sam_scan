# docscanner_kit

Dependency-free document scanning for Flutter: detects the page in a photo,
flattens its perspective, removes shadows and improves the image.

No Google services, no native libraries, no third-party packages. The whole
pipeline runs on plain RGBA buffers in Dart; only decoding and PNG encoding go
through `dart:ui`, which ships with every Flutter engine.

## What it does

1. **Detect** the document area in a photo.
2. **Flatten** the perspective into a straight page.
3. **Enhance** the page: removes uneven lighting and shadows, stretches
   contrast, and offers three looks â€” enhanced colour, grayscale and
   black-and-white for text.

If no convincing page is found, the whole photo is used and the contrast step
still runs. The result reports `edgesDetected: false` so the UI can offer manual
corner adjustment.

## Install

```yaml
dependencies:
  docscanner_kit: ^0.1.0
```

## Quick start

```dart
import 'package:docscanner_kit/docscanner_kit.dart';

final scanner = const DocumentScanner();

// One call does detect + flatten + enhance.
final png = await scanner.processToPng(photoBytes);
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
  final png = await scanner.processToPng(photoBytes);
  // Upload `png` to your backend.
}
```

The same call works for a photo from the gallery; the scanner treats both the
same way. The pixel work runs on a background isolate through Flutter's
`compute`, so a large photo does not freeze the UI (on the web, where isolates
do not exist, it runs on the main isolate).

### Filter per document type

```dart
final textPng = await scanner.processToPng(
  photoBytes,
  filter: ScanFilter.blackWhite,
);
```

### Step by step (for a preview or corner editor)

```dart
final source = await decodeScanImage(photoBytes);
final result = scanner.processImage(source);
final png = await encodePng(result.image);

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
| `DocumentScanner` | Entry point: `processImage`, `processBytes`, `processToPng` |
| `ScanResult` | Output image, detected quad and `edgesDetected` flag |
| `ScanFilter` | `enhancedColor`, `grayscale`, `blackWhite` |
| `DocumentQuad` / `ScanPoint` | Document corners, in image coordinates |
| `ScanImage` | Raw RGBA buffer used by the core |
| `decodeScanImage` / `encodePng` | Bridge to Flutter's image codec |

## Limitations

- Output is PNG, because PNG is the only format Flutter's engine can encode
  without another package.
- Detection assumes a bright page on a darker background, which covers the
  usual photo of a lab report. Complex scenes need manual corners.
- Very large photos are scaled down to `maxOutputDimension` before processing.

## Example

A small runnable example with a bundled sample photo lives in
[`example/`](example/).

## License

MIT â€” see [LICENSE](LICENSE).
