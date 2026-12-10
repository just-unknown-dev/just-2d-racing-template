// A pixel canvas for the template's art tools: colours as 0xAARRGGBB, drawn
// one art pixel at a time, written as PNG (scaled up by whole pixels when
// asked). Pure Dart: dart:io's zlib does the compression.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// A picture of [width] by [height] art pixels, clear to start with.
final class Canvas {
  /// A clear picture.
  Canvas(this.width, this.height) : pixels = Uint32List(width * height);

  final int width, height;

  /// Its pixels, row by row, 0xAARRGGBB.
  final Uint32List pixels;

  /// The pixel at ([x], [y]), clear outside.
  int get(int x, int y) => x < 0 || y < 0 || x >= width || y >= height ? 0 : pixels[y * width + x];

  /// Sets the pixel at ([x], [y]) to [c]; nothing outside.
  void set(int x, int y, int c) {
    if (x < 0 || y < 0 || x >= width || y >= height) return;
    pixels[y * width + x] = c;
  }

  /// Lays [c] over the pixel at ([x], [y]) by its alpha.
  void blend(int x, int y, int c) {
    if (x < 0 || y < 0 || x >= width || y >= height) return;
    final a = (c >>> 24) / 255;
    if (a <= 0) return;
    final i = y * width + x;
    pixels[i] = a >= 1 ? c : over(pixels[i], c);
  }

  /// A filled rectangle.
  void rect(int x, int y, int w, int h, int c) {
    for (var j = y; j < y + h; j++) {
      for (var i = x; i < x + w; i++) {
        blend(i, j, c);
      }
    }
  }

  /// A filled ellipse about ([cx], [cy]).
  void ellipse(double cx, double cy, double rx, double ry, int c) {
    for (var j = (cy - ry).floor(); j <= (cy + ry).ceil(); j++) {
      for (var i = (cx - rx).floor(); i <= (cx + rx).ceil(); i++) {
        final dx = (i + 0.5 - cx) / rx, dy = (j + 0.5 - cy) / ry;
        if (dx * dx + dy * dy <= 1) blend(i, j, c);
      }
    }
  }

  /// [src] drawn with its top left at ([dx], [dy]).
  void paste(Canvas src, int dx, int dy) {
    for (var y = 0; y < src.height; y++) {
      for (var x = 0; x < src.width; x++) {
        blend(dx + x, dy + y, src.get(x, y));
      }
    }
  }

  /// The part from ([x0], [y0]) to ([x1], [y1]), not including the far edges.
  Canvas crop(int x0, int y0, int x1, int y1) {
    final out = Canvas(x1 - x0, y1 - y0);
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        out.set(x - x0, y - y0, get(x, y));
      }
    }
    return out;
  }

  /// Draws a one-pixel [c] edge round every opaque pixel, outside it.
  void outline(int c) {
    final copy = Uint32List.fromList(pixels);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (copy[y * width + x] >>> 24 != 0) continue;
        var near = false;
        for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
          final nx = x + dx, ny = y + dy;
          if (nx >= 0 && ny >= 0 && nx < width && ny < height && copy[ny * width + nx] >>> 24 > 128) near = true;
        }
        if (near) pixels[y * width + x] = c;
      }
    }
  }

  /// Writes it to [path] as a PNG, each art pixel [scale] by [scale].
  void writePng(String path, {int scale = 1}) {
    final w = width * scale, h = height * scale;
    final raw = BytesBuilder(copy: false);
    final row = Uint8List(1 + w * 4);
    for (var y = 0; y < h; y++) {
      row[0] = 0; // no filter
      final sy = y ~/ scale;
      for (var x = 0; x < w; x++) {
        final c = pixels[sy * width + x ~/ scale];
        final o = 1 + x * 4;
        row[o] = (c >> 16) & 0xFF;
        row[o + 1] = (c >> 8) & 0xFF;
        row[o + 2] = c & 0xFF;
        row[o + 3] = (c >>> 24) & 0xFF;
      }
      raw.add(Uint8List.fromList(row));
    }
    final out = BytesBuilder(copy: false)..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    void chunk(String type, List<int> data) {
      final len = ByteData(4)..setUint32(0, data.length);
      out.add(len.buffer.asUint8List());
      final body = [...type.codeUnits, ...data];
      out.add(body);
      final crc = ByteData(4)..setUint32(0, _crc32(body));
      out.add(crc.buffer.asUint8List());
    }

    final header = ByteData(13)
      ..setUint32(0, w)
      ..setUint32(4, h)
      ..setUint8(8, 8) // bits per channel
      ..setUint8(9, 6) // RGBA
      ..setUint8(10, 0)
      ..setUint8(11, 0)
      ..setUint8(12, 0);
    chunk('IHDR', header.buffer.asUint8List());
    chunk('IDAT', ZLibCodec(level: 9).encode(raw.takeBytes()));
    chunk('IEND', const []);
    File(path)
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(out.takeBytes());
  }
}

/// [top] laid over [under] by [top]'s alpha.
int over(int under, int top) {
  final a = (top >>> 24) / 255;
  if (a >= 1) return top;
  if (a <= 0) return under;
  final ua = (under >>> 24) / 255;
  final oa = a + ua * (1 - a);
  int ch(int shift) {
    final t = (top >> shift) & 0xFF, u = (under >> shift) & 0xFF;
    return oa <= 0 ? 0 : ((t * a + u * ua * (1 - a)) / oa).round().clamp(0, 255);
  }

  return (oa * 255).round() << 24 | ch(16) << 16 | ch(8) << 8 | ch(0);
}

/// [a] and [b] mixed, [t] of the way to [b].
int mix(int a, int b, double t) {
  int ch(int shift) => (((a >> shift) & 0xFF) + (((b >> shift) & 0xFF) - ((a >> shift) & 0xFF)) * t).round().clamp(0, 255);
  return ch(24) << 24 | ch(16) << 16 | ch(8) << 8 | ch(0);
}

/// [c] with alpha [alpha] (0..255).
int withAlpha(int c, int alpha) => (alpha & 0xFF) << 24 | c & 0xFFFFFF;

/// A stable value in 0..1 for the pixel ([x], [y]).
double noise(int x, int y, [int seed = 0]) {
  var h = x * 374761393 + y * 668265263 + seed * 2147483647;
  h = (h ^ (h >> 13)) * 1274126177;
  h = h ^ (h >> 16);
  return (h & 0xFFFF) / 0xFFFF;
}

/// Smooth noise over cells [cell] pixels wide, 0..1.
double smoothNoise(double x, double y, double cell, [int seed = 0]) {
  final gx = x / cell, gy = y / cell;
  final x0 = gx.floor(), y0 = gy.floor();
  final fx = gx - x0, fy = gy - y0;
  double s(double t) => t * t * (3 - 2 * t);
  final a = noise(x0, y0, seed), b = noise(x0 + 1, y0, seed);
  final c = noise(x0, y0 + 1, seed), d = noise(x0 + 1, y0 + 1, seed);
  final top = a + (b - a) * s(fx), bottom = c + (d - c) * s(fx);
  return top + (bottom - top) * s(fy);
}

final List<int> _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
  }
  return c;
});

int _crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >>> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

/// The nearest whole number of [v], for drawing.
int px(double v) => v.floor();

/// The distance between two points.
double dist(double ax, double ay, double bx, double by) => math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay));
