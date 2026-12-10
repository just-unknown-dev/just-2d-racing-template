// The circuit, as both tools draw and build it: the middle of the road as a
// closed curve, the road's width, the kerbs, the run-off, the walls, the
// grid, and how the picture is cut into sprites. Pure Dart, so the picture
// tool runs without Flutter and the scene tool reads the same numbers.
//
// World units, +Y down the screen; 16 units make a metre (the track's
// RaceTrack2DComponent.unitsPerMetre). The race runs clockwise: along the
// top to the right from the start line, down the east side, back along the
// bottom through the infield loop, up the west side.

import 'dart:math' as math;

/// A point or a direction on the plane.
typedef P = ({double x, double y});

/// The circuit's numbers and shape.
abstract final class Circuit {
  /// The track's name.
  static const String name = 'Coral Bay';

  /// World units in a metre.
  static const double unitsPerMetre = 16;

  /// The road's half width: 11 m of asphalt.
  static const double halfWidth = 90;

  /// The kerbs, from the road's edge outwards.
  static const double kerb = 18;

  /// From the middle of the road to the wall's face.
  static const double wall = 214;

  /// How thick the wall is.
  static const double wallThickness = 18;

  /// The world the picture covers, from (0, 0).
  static const double width = 4800, height = 2880;

  /// World units an art pixel covers.
  static const int artScale = 3;

  /// The picture's size, art pixels.
  static const int artWidth = 1600, artHeight = 960;

  /// The picture is cut into sprites this many art pixels square.
  static const int chunk = 320;

  /// Waypoints, one every this many units along the line.
  static const double waypointStep = 150;

  /// The points the middle of the road passes through, in race order; the
  /// first is on the start line.
  static const List<P> control = [
    (x: 1500, y: 520),
    (x: 2500, y: 520),
    (x: 3450, y: 530),
    (x: 4020, y: 620),
    (x: 4310, y: 930),
    (x: 4360, y: 1420),
    (x: 4250, y: 1920),
    (x: 3980, y: 2260),
    (x: 3480, y: 2390),
    (x: 3000, y: 2330),
    (x: 2720, y: 2120),
    (x: 2640, y: 1760),
    (x: 2520, y: 1430),
    (x: 2200, y: 1260),
    (x: 1860, y: 1340),
    (x: 1720, y: 1680),
    (x: 1760, y: 2050),
    (x: 1600, y: 2360),
    (x: 1120, y: 2440),
    (x: 680, y: 2310),
    (x: 470, y: 1900),
    (x: 450, y: 1320),
    (x: 560, y: 850),
    (x: 880, y: 560),
  ];

  /// The middle of the road, a point every [step] units round, from the
  /// start line: a centripetal Catmull-Rom curve through [control].
  static List<P> centre({double step = 6}) {
    final n = control.length;
    final dense = <P>[];
    for (var i = 0; i < n; i++) {
      final p0 = control[(i - 1 + n) % n], p1 = control[i], p2 = control[(i + 1) % n], p3 = control[(i + 2) % n];
      for (var k = 0; k < 64; k++) {
        dense.add(_catmull(p0, p1, p2, p3, k / 64));
      }
    }
    // Evenly spaced by length.
    final out = <P>[dense.first];
    var carry = 0.0;
    for (var i = 0; i < dense.length; i++) {
      final a = dense[i], b = dense[(i + 1) % dense.length];
      final len = _dist(a, b);
      var t = step - carry;
      while (t <= len) {
        final k = t / len;
        out.add((x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k));
        t += step;
      }
      carry = len - (t - step);
    }
    // The last one would sit on the first.
    if (_dist(out.last, out.first) < step * 0.5) out.removeLast();
    return out;
  }

  static P _catmull(P p0, P p1, P p2, P p3, double t) {
    double knot(double ti, P a, P b) => ti + math.pow(_dist(a, b), 0.5).toDouble();
    final t0 = 0.0, t1 = knot(t0, p0, p1), t2 = knot(t1, p1, p2), t3 = knot(t2, p2, p3);
    final tt = t1 + (t2 - t1) * t;
    P lerp(P a, P b, double ta, double tb) {
      final k = (tt - ta) / (tb - ta);
      return (x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k);
    }

    final a1 = lerp(p0, p1, t0, t1), a2 = lerp(p1, p2, t1, t2), a3 = lerp(p2, p3, t2, t3);
    final b1 = lerp(a1, a2, t0, t2), b2 = lerp(a2, a3, t1, t3);
    return lerp(b1, b2, t1, t2);
  }

  static double _dist(P a, P b) => math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));

  /// The unit direction of [line] at [i].
  static P directionAt(List<P> line, int i) {
    final n = line.length;
    final a = line[(i - 1 + n) % n], b = line[(i + 1) % n];
    final d = _dist(a, b);
    return (x: (b.x - a.x) / d, y: (b.y - a.y) / d);
  }

  /// The driver's right of a direction on a screen with +Y down.
  static P rightOf(P d) => (x: -d.y, y: d.x);

  /// How sharply [line] turns at [i]: radians per unit, above 0 to the
  /// right (clockwise on screen).
  static double curvatureAt(List<P> line, int i, {int span = 6}) {
    final n = line.length;
    final a = directionAt(line, (i - span + n) % n), b = directionAt(line, (i + span) % n);
    final cross = a.x * b.y - a.y * b.x;
    final dot = a.x * b.x + a.y * b.y;
    final len = _dist(line[(i - span + n) % n], line[(i + span) % n]);
    return math.atan2(cross, dot) / len;
  }

  /// [line] moved [lateral] units to the driver's right everywhere.
  static List<P> offset(List<P> line, double lateral) => [
    for (var i = 0; i < line.length; i++)
      () {
        final r = rightOf(directionAt(line, i));
        return (x: line[i].x + r.x * lateral, y: line[i].y + r.y * lateral);
      }(),
  ];

  /// The racing line's waypoints: a point every [waypointStep] or so, the
  /// first on the start line.
  static List<P> waypoints() {
    final line = centre();
    final every = (waypointStep / 6).round();
    return [for (var i = 0; i < line.length; i += every) line[i]];
  }

  /// The walls: the middle of each, to the left and to the right of the
  /// road, in race order.
  static (List<P>, List<P>) walls({double step = 48}) {
    final line = centre(step: step);
    final at = wall + wallThickness / 2;
    return (offset(line, -at), offset(line, at));
  }

  /// The four grid slots behind the start line: where each car stands and
  /// the angle it faces (+X at 0), pole first, staggered left and right.
  static List<(P, double)> grid() {
    final line = centre();
    final n = line.length;
    return [
      for (var slot = 0; slot < 4; slot++)
        () {
          // Pole 70 units behind the line, then every 100.
          final back = ((70 + slot * 100) / 6).round();
          final i = (n - back) % n;
          final d = directionAt(line, i);
          final r = rightOf(d);
          final side = slot.isEven ? -42.0 : 42.0;
          return ((x: line[i].x + r.x * side, y: line[i].y + r.y * side), math.atan2(d.y, d.x));
        }(),
    ];
  }

  /// The picture's sprites: each one's file name, its art-pixel rectangle
  /// (a pixel past each inner edge, so no seam shows between two) and
  /// where its middle is in the world.
  static List<({String file, int x0, int y0, int x1, int y1, P centre})> chunks() => [
    for (var cy = 0; cy * chunk < artHeight; cy++)
      for (var cx = 0; cx * chunk < artWidth; cx++)
        () {
          final x0 = math.max(0, cx * chunk - 1), y0 = math.max(0, cy * chunk - 1);
          final x1 = math.min(artWidth, (cx + 1) * chunk + 1), y1 = math.min(artHeight, (cy + 1) * chunk + 1);
          return (
            file: 'track_${cx}_$cy.png',
            x0: x0,
            y0: y0,
            x1: x1,
            y1: y1,
            centre: (x: (x0 + x1) / 2 * artScale, y: (y0 + y1) / 2 * artScale),
          );
        }(),
  ];
}
