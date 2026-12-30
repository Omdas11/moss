import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Edge contrast at a common scale plus a difference hash for burst review.
(double, int) quality(Uint8List data) {
  final full = img.decodeImage(data)!;
  final image = img.copyResize(
    full,
    width: 128,
    height: 128,
    interpolation: img.Interpolation.average,
  );
  double sum = 0, squares = 0;
  double y(int x, int y) => image.getPixel(x, y).luminance.toDouble();
  for (int j = 1; j < 127; j++) {
    for (int i = 1; i < 127; i++) {
      final edge =
          y(i - 1, j) + y(i + 1, j) + y(i, j - 1) + y(i, j + 1) - 4 * y(i, j);
      sum += edge;
      squares += edge * edge;
    }
  }
  final small = img.copyResize(
    image,
    width: 9,
    height: 8,
    interpolation: img.Interpolation.average,
  );
  var hash = 0;
  for (var j = 0; j < 8; j++) {
    for (var i = 0; i < 8; i++) {
      hash =
          (hash << 1) |
          (small.getPixel(i, j).luminance > small.getPixel(i + 1, j).luminance
              ? 1
              : 0);
    }
  }
  const n = 126 * 126;
  return (squares / n - (sum / n) * (sum / n), hash);
}

int distance(int a, int b) {
  var x = a ^ b, count = 0;
  while (x != 0) {
    x &= x - 1;
    count++;
  }
  return count;
}
