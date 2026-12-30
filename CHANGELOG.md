## 0.3.0

- Perspective warp now samples with Catmull-Rom bicubic interpolation and
  fixes a half-pixel shift, so text stays crisper after flattening.
- Strongly reduced outputs are box-prefiltered to avoid aliasing.
- Black-and-white mode now uses Sauvola's adaptive threshold based on the local
  mean and contrast.
- Enhanced colour removes colour casts per channel, and sharpening only
  touches real edges with a capped amount.

## 0.2.0

- Add a pure-Dart baseline JPEG encoder (`encodeJpeg`) with adjustable quality.
- Add `DocumentScanner.processToBytes` and `ScanOutputFormat` (`auto`, `png`,
  `jpeg`). The default `auto` encodes colour and grayscale pages as JPEG and
  keeps black-and-white pages as PNG.
- Add `DocumentScanner.encodeImage` for callers that already have a
  `ScanResult`.
- Add CI and automated pub.dev publishing workflows.

## 0.1.0

- Initial release.
- Detect the document quad in a photo by finding the largest bright region.
- Flatten perspective into a straight page with homography warping.
- Remove uneven lighting, stretch contrast, and offer three filters:
  enhanced colour, grayscale, and adaptive black-and-white.
- Decode JPEG/PNG input and encode PNG output through Flutter's engine, with
  no third-party dependencies.
- Run the pixel pipeline on a background isolate through `compute`, so the UI
  stays responsive on large photos.
- Support manual corner adjustment through `DocumentQuad`.
