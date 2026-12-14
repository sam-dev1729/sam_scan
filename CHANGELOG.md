## 0.1.0

- Initial release.
- Detect the document quad in a photo by finding the largest bright region.
- Flatten perspective into a straight page with homography warping.
- Remove uneven lighting, stretch contrast, and offer three filters:
  enhanced colour, grayscale, and adaptive black-and-white.
- Decode JPEG/PNG input and encode PNG output through Flutter's engine, with
  no third-party dependencies.
- Support manual corner adjustment through `DocumentQuad`.
