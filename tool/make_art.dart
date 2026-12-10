// Draws the game's pictures, pixel by pixel, into assets/sprites/:
//
// - the circuit (tool/track/circuit.dart's shape): asphalt, the start line
//   and the grid's boxes, kerbs on the corners, gravel on their outside,
//   grass, the tyre walls, trees and a grandstand; one picture cut into
//   sprites (track/track_X_Y.png), each art pixel three world units;
// - the cars, seen from above and facing +X, in four liveries, and the
//   ghost's see-through one (cars/*.png), written three pixels to an art
//   pixel so a car's PNG is its size in the world.
//
//   dart run tool/make_art.dart [--preview <file.png>]
//
// --preview also writes the whole circuit as one picture, to look at.
//
// Everything here is made in code and CC0 (see LICENSES.md). The scene that
// places the sprites is tool/make_track.dart's.

import 'dart:io';
import 'dart:math' as math;

import 'art/canvas.dart';
import 'track/circuit.dart';

// The palette.
const _grass = 0xFF5FA046, _grassStripe = 0xFF59993F, _grassDark = 0xFF4B8A39, _grassLight = 0xFF72B352;
const _asphalt = 0xFF4C505A, _asphaltDark = 0xFF464A53, _asphaltLight = 0xFF535761;
const _white = 0xFFEDEFF2, _coral = 0xFFF5746F, _coralDark = 0xFFC9504C;
const _gravel = 0xFFDCC69C, _gravelDark = 0xFFC7AF84, _gravelLight = 0xFFE8D6B0;
const _tyre = 0xFF24262C, _ink = 0xFF07070F;
const _treeDark = 0xFF2C6431, _tree = 0xFF3B8240, _treeLight = 0xFF57A54D, _treeHi = 0xFF7CC062;

void main(List<String> args) {
  final started = DateTime.now();
  final i = args.indexOf('--preview');
  _cars();
  _track(preview: i >= 0 && i + 1 < args.length ? args[i + 1] : null);
  stdout.writeln('Done in ${DateTime.now().difference(started).inMilliseconds} ms.');
}

// ── Cars ────────────────────────────────────────────────────────────────

/// The liveries: file name, body, its shade, its light, the stripe.
const _liveries = [
  ('car_coral', 0xFFF5746F, 0xFFC9504C, 0xFFFFA49C, 0xFFFFFFFF),
  ('car_teal', 0xFF2BB3A3, 0xFF1A7F7A, 0xFF6FE0CF, 0xFF07070F),
  ('car_gold', 0xFFF2C14E, 0xFFC9952B, 0xFFFFE08A, 0xFF07070F),
  ('car_violet', 0xFF8C6BD6, 0xFF6648A8, 0xFFB9A2F0, 0xFFFFFFFF),
];

void _cars() {
  for (final (name, body, shade, light, stripe) in _liveries) {
    _car(body, shade, light, stripe).writePng('assets/sprites/cars/$name.png', scale: Circuit.artScale);
  }
  // The ghost: the car's shape in pale blue, half there.
  final ghost = _car(0xFFBFE6FF, 0xFF8FC4EA, 0xFFE6F6FF, 0xFFFFFFFF, outline: 0xFFE6F6FF);
  for (var i = 0; i < ghost.pixels.length; i++) {
    final c = ghost.pixels[i];
    if (c >>> 24 != 0) ghost.pixels[i] = withAlpha(mix(c, 0xFFD8F1FF, 0.55), 0x8C);
  }
  ghost.writePng('assets/sprites/cars/car_ghost.png', scale: Circuit.artScale);
  stdout.writeln('cars: ${_liveries.length} liveries and the ghost, 24 x 14 art pixels');
}

/// A car seen from above, facing +X: 22 by 12 art pixels before its
/// outline. B body, L its light, D its shade, N the stripe, G glass, g a
/// glint, S the rear wing, T tail lights, H headlights, K tyres.
const _carPixels = [
  '...KKKK.......KKKK....',
  '..LLLLLL.....LLLLLL...',
  'SLBBBBBBBBBBBBBBBBBBL.',
  'STBBBBBGGGGGGGBBBBBBBH',
  'SBBBBBGGLLLLLgGBBBBBBB',
  'SNNNNNGGLLLLLGGBNNNNNN',
  'SNNNNNGGLLLLLGGBNNNNNN',
  'SBBBBBGGLLLLLGGBBBBBBB',
  'STBBBBBGGGGGGGBBBBBBBH',
  'SDBBBBBBBBBBBBBBBBBBD.',
  '..DDDDDD.....DDDDDD...',
  '...KKKK.......KKKK....',
];

/// A car 24 by 14 art pixels in a livery, facing +X (its front on the
/// right), its left side up the picture.
Canvas _car(int body, int shade, int light, int stripe, {int outline = _ink}) {
  final colours = {
    'B': body,
    'L': light,
    'D': shade,
    'N': stripe,
    'G': 0xFF26334A,
    'g': 0xFF8FB2D6,
    'S': 0xFF2A2D33,
    'T': 0xFFE03A3A,
    'H': 0xFFFFF2B0,
    'K': 0xFF1C1D22,
  };
  final c = Canvas(24, 14);
  for (var y = 0; y < _carPixels.length; y++) {
    for (var x = 0; x < _carPixels[y].length; x++) {
      final col = colours[_carPixels[y][x]];
      if (col != null) c.set(x + 1, y + 1, col);
    }
  }
  c.outline(outline);
  return c;
}

// ── The circuit ─────────────────────────────────────────────────────────

void _track({String? preview}) {
  final line = Circuit.centre();
  final n = line.length;
  final s = List<double>.filled(n + 1, 0);
  for (var i = 0; i < n; i++) {
    final a = line[i], b = line[(i + 1) % n];
    s[i + 1] = s[i] + dist(a.x, a.y, b.x, b.y);
  }
  // Where the corners are: kerbs on both sides, gravel on the outside.
  final turn = [for (var i = 0; i < n; i++) Circuit.curvatureAt(line, i, span: 8)];
  final corner = List<double>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    // Spread a little before and after, so the kerbs start before the turn.
    var k = 0.0;
    for (var j = -14; j <= 14; j++) {
      final v = turn[(i + j + n) % n];
      if (v.abs() > k.abs()) k = v;
    }
    corner[i] = k;
  }

  // Segments by cell, to find the nearest quickly.
  const cell = 100.0;
  final cols = (Circuit.width / cell).ceil(), rows = (Circuit.height / cell).ceil();
  final cells = List<List<int>>.generate(cols * rows, (_) => []);
  for (var i = 0; i < n; i++) {
    final a = line[i], b = line[(i + 1) % n];
    final cx0 = (math.min(a.x, b.x) / cell).floor(), cx1 = (math.max(a.x, b.x) / cell).floor();
    final cy0 = (math.min(a.y, b.y) / cell).floor(), cy1 = (math.max(a.y, b.y) / cell).floor();
    for (var cy = cy0; cy <= cy1; cy++) {
      for (var cx = cx0; cx <= cx1; cx++) {
        if (cx >= 0 && cy >= 0 && cx < cols && cy < rows) cells[cy * cols + cx].add(i);
      }
    }
  }

  const w = Circuit.artWidth, h = Circuit.artHeight, k3 = Circuit.artScale;
  final pic = Canvas(w, h);
  // How far each art pixel is from the middle of the road (for the trees).
  final far = List<double>.filled(w * h, double.infinity);
  const reach = 3; // cells round a pixel searched: 300 units
  final grid = Circuit.grid();
  for (var ay = 0; ay < h; ay++) {
    for (var ax = 0; ax < w; ax++) {
      final wx = (ax + 0.5) * k3, wy = (ay + 0.5) * k3;
      final ccx = (wx / cell).floor(), ccy = (wy / cell).floor();
      var best = double.infinity, bestI = -1, bestT = 0.0, lateral = 0.0;
      for (var cy = math.max(0, ccy - reach); cy <= math.min(rows - 1, ccy + reach); cy++) {
        for (var cx = math.max(0, ccx - reach); cx <= math.min(cols - 1, ccx + reach); cx++) {
          for (final i in cells[cy * cols + cx]) {
            final a = line[i], b = line[(i + 1) % n];
            final dx = b.x - a.x, dy = b.y - a.y;
            final len2 = dx * dx + dy * dy;
            final t = (((wx - a.x) * dx + (wy - a.y) * dy) / len2).clamp(0.0, 1.0);
            final px = a.x + dx * t - wx, py = a.y + dy * t - wy;
            final d = px * px + py * py;
            if (d < best) {
              best = d;
              bestI = i;
              bestT = t;
              // Right of (dx, dy) on a screen with +Y down is (-dy, dx).
              lateral = ((wx - a.x) * -dy + (wy - a.y) * dx) / math.sqrt(len2);
            }
          }
        }
      }
      far[ay * w + ax] = math.sqrt(best);
      pic.set(ax, ay, _ground(ax, ay, wx, wy, bestI < 0 ? null : (lateral, s[bestI] + (s[bestI + 1] - s[bestI]) * bestT, corner[bestI]), grid));
    }
  }
  _grandstand(pic);
  _trees(pic, far);

  Directory('assets/sprites/track').createSync(recursive: true);
  for (final f in Directory('assets/sprites/track').listSync()) {
    if (f is File && f.path.endsWith('.png')) f.deleteSync();
  }
  if (preview != null) pic.writePng(preview);
  for (final c in Circuit.chunks()) {
    pic.crop(c.x0, c.y0, c.x1, c.y1).writePng('assets/sprites/track/${c.file}');
  }
  stdout.writeln('track: ${w}x$h art pixels in ${Circuit.chunks().length} sprites, lap ${s[n].round()} units');
}

/// The ground at art pixel ([ax], [ay]), world ([wx], [wy]): what the road
/// makes of it, given how far right of the line it is, how far round, and
/// how the line turns there (null: far from the road).
int _ground(int ax, int ay, double wx, double wy, (double, double, double)? road, List<(P, double)> grid) {
  final grass = _grassAt(ax, ay);
  if (road == null) return grass;
  final (lateral, along, turn) = road;
  final a = lateral.abs();
  const half = Circuit.halfWidth;
  final inCorner = turn.abs() > 1 / 1100;
  // The outside of a turn: left of a right-hander, right of a left-hander.
  final outside = inCorner && (turn > 0 ? lateral < 0 : lateral > 0);

  if (a < half - 6) {
    // The start line: a chequered band across the road.
    if (along < 12 && along >= 0) {
      final check = ((along / 6).floor() + ((lateral + 300) / 6).floor()).isEven;
      return check ? _white : _ink;
    }
    final gridMark = _gridMark(wx, wy, grid);
    if (gridMark) return _white;
    final v = smoothNoise(ax.toDouble(), ay.toDouble(), 9, 3);
    var c = v < 0.3 ? _asphaltDark : (v > 0.74 ? _asphaltLight : _asphalt);
    final speck = noise(ax, ay, 11);
    if (speck > 0.985) c = _asphaltLight;
    if (speck < 0.012) c = _asphaltDark;
    // Rubber laid down on the line through the corners.
    if (inCorner && a < 22 && noise(ax, ay, 5) > 0.55) c = mix(c, 0xFF2E3138, 0.5);
    return c;
  }
  if (a < half) return _white;
  if (inCorner && a < half + Circuit.kerb) {
    final stripe = (along / 24).floor().isEven;
    if (a >= half + Circuit.kerb - 3) return stripe ? _coralDark : 0xFFC9CCD2;
    return stripe ? _coral : _white;
  }
  if (a < Circuit.wall) {
    if (outside && a > half + Circuit.kerb + 3 && a < Circuit.wall - 8) {
      final v = noise(ax, ay, 7);
      return v > 0.82 ? _gravelDark : (v < 0.08 ? _gravelLight : _gravel);
    }
    return grass;
  }
  if (a < Circuit.wall + Circuit.wallThickness) {
    // The tyre wall: bundles painted coral and white, dark between.
    final t = a - Circuit.wall;
    if (t < 3 || t >= Circuit.wallThickness - 3) return _tyre;
    final block = along / 30;
    if (block - block.floor() < 0.1) return _tyre;
    return block.floor().isEven ? _coral : _white;
  }
  // The wall's shadow on the grass behind it.
  if (a < Circuit.wall + Circuit.wallThickness + 6) return mix(grass, _ink, 0.25);
  return grass;
}

/// The grass: mown in stripes, with a little noise.
int _grassAt(int ax, int ay) {
  final stripe = ((ax + ay * 0.35) / 22).floor().isEven;
  var c = stripe ? _grass : _grassStripe;
  final v = noise(ax, ay, 1);
  if (v > 0.93) c = _grassLight;
  if (v < 0.05) c = _grassDark;
  return c;
}

/// Whether world ([wx], [wy]) is on the white box painted at a grid slot:
/// a line across the front of the slot and a short one each side.
bool _gridMark(double wx, double wy, List<(P, double)> grid) {
  for (final (p, angle) in grid) {
    final fx = math.cos(angle), fy = math.sin(angle);
    final dx = wx - p.x, dy = wy - p.y;
    final along = dx * fx + dy * fy, across = -dx * fy + dy * fx;
    // The front line, ahead of the car's nose.
    if (along > 40 && along < 46 && across.abs() < 30) return true;
    // The sides, running back from it.
    if (along > 22 && along <= 46 && (across.abs() - 30).abs() < 3) return true;
  }
  return false;
}

/// The grandstand along the main straight, outside the wall above it.
void _grandstand(Canvas pic) {
  const x0 = 430, x1 = 980, y0 = 22, y1 = 88;
  // Its shadow, then the stand: a roof at the back, rows of people facing
  // the track, a rail in front.
  pic.rect(x0 + 3, y0 + 3, x1 - x0, y1 - y0, withAlpha(_ink, 0x50));
  pic.rect(x0, y0, x1 - x0, 20, 0xFF8E96A3);
  for (var x = x0; x < x1; x += 6) {
    pic.rect(x, y0, 1, 20, 0xFF7A818D);
  }
  pic.rect(x0, y0 + 20, x1 - x0, 2, 0xFF5E6470);
  const shirts = [0xFFF5746F, 0xFF2BB3A3, 0xFFF2C14E, 0xFF8C6BD6, 0xFFEDEFF2, 0xFF4E8FE0, 0xFF3A3150];
  for (var y = y0 + 22; y < y1 - 4; y++) {
    final seatRow = (y - y0 - 22) % 4;
    for (var x = x0; x < x1; x++) {
      if (seatRow == 3) {
        pic.set(x, y, 0xFF6F7682); // a step
        continue;
      }
      final r = noise(x ~/ 2, y ~/ 4, 21);
      if (r < 0.15) {
        pic.set(x, y, 0xFFB7BEC8); // an empty seat
      } else {
        final person = shirts[(noise(x ~/ 2, y ~/ 4, 22) * shirts.length).floor() % shirts.length];
        pic.set(x, y, seatRow == 0 ? 0xFFE9C4A0 : person); // heads, then shirts
      }
    }
  }
  pic.rect(x0, y1 - 4, x1 - x0, 4, 0xFFDDE1E7);
  pic.rect(x0, y1 - 4, x1 - x0, 1, 0xFF9AA1AC);
  // Its name on the roof, in blocks.
  _blockText(pic, 'CORAL BAY', x0 + 12, y0 + 6, _coral);
}

/// [text] in a 3 x 5 pixel font at ([x], [y]).
void _blockText(Canvas pic, String text, int x, int y, int col) {
  const font = {
    'A': ['010', '101', '111', '101', '101'],
    'B': ['110', '101', '110', '101', '110'],
    'C': ['011', '100', '100', '100', '011'],
    'L': ['100', '100', '100', '100', '111'],
    'O': ['010', '101', '101', '101', '010'],
    'R': ['110', '101', '110', '101', '101'],
    'Y': ['101', '101', '010', '010', '010'],
    ' ': ['000', '000', '000', '000', '000'],
  };
  var cx = x;
  for (final ch in text.split('')) {
    final g = font[ch]!;
    for (var r = 0; r < 5; r++) {
      for (var c = 0; c < 3; c++) {
        if (g[r][c] == '1') pic.rect(cx + c * 2, y + r * 2, 2, 2, col);
      }
    }
    cx += 8;
  }
}

/// Trees on the grass well clear of the walls, never on the grandstand.
void _trees(Canvas pic, List<double> far) {
  final rng = math.Random(4);
  const step = 26;
  final placed = <(double, double, double)>[];
  for (var gy = 0; gy < pic.height; gy += step) {
    for (var gx = 0; gx < pic.width; gx += step) {
      final x = gx + rng.nextDouble() * step, y = gy + rng.nextDouble() * step;
      final r = 7 + rng.nextDouble() * 6;
      if (rng.nextDouble() < 0.35) continue;
      final ix = x.floor().clamp(0, pic.width - 1), iy = y.floor().clamp(0, pic.height - 1);
      final clear = far[iy * pic.width + ix] / Circuit.artScale;
      if (clear < (Circuit.wall + Circuit.wallThickness) / Circuit.artScale + r + 6) continue;
      if (x > 420 && x < 990 && y < 100) continue; // the grandstand
      placed.add((x, y, r));
    }
  }
  // Shadows first, so no tree's shadow falls on another's crown.
  for (final (x, y, r) in placed) {
    pic.ellipse(x + 3, y + 3, r, r * 0.9, withAlpha(_ink, 0x48));
  }
  for (final (x, y, r) in placed) {
    pic.ellipse(x, y, r, r, _treeDark);
    pic.ellipse(x - 0.6, y - 0.8, r - 1.4, r - 1.4, _tree);
    pic.ellipse(x - r * 0.25, y - r * 0.3, r * 0.55, r * 0.5, _treeLight);
    pic.ellipse(x - r * 0.38, y - r * 0.42, r * 0.22, r * 0.2, _treeHi);
  }
}
