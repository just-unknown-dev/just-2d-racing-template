// Checks the circuit's shape: no corner too tight for its walls, no wall
// over another part of the road, the length of a lap.
//
//   dart run tool/track/check_circuit.dart
import 'dart:io';
import 'dart:math' as math;

import 'circuit.dart';

void main() {
  final line = Circuit.centre();
  var length = 0.0;
  for (var i = 0; i < line.length; i++) {
    final a = line[i], b = line[(i + 1) % line.length];
    length += math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y));
  }
  var tightest = double.infinity;
  var at = 0;
  for (var i = 0; i < line.length; i++) {
    final k = Circuit.curvatureAt(line, i).abs();
    if (k > 1e-9 && 1 / k < tightest) {
      tightest = 1 / k;
      at = i;
    }
  }
  // Every wall point must be at least the wall's distance from the whole
  // line, or it stands on another part of the road.
  final (left, right) = Circuit.walls();
  var worst = double.infinity;
  P? worstAt;
  for (final w in [...left, ...right]) {
    var best = double.infinity;
    for (final p in line) {
      final d = math.sqrt((p.x - w.x) * (p.x - w.x) + (p.y - w.y) * (p.y - w.y));
      if (d < best) best = d;
    }
    if (best < worst) {
      worst = best;
      worstAt = w;
    }
  }
  var minX = double.infinity, minY = double.infinity, maxX = -double.infinity, maxY = -double.infinity;
  for (final w in [...left, ...right]) {
    minX = math.min(minX, w.x);
    minY = math.min(minY, w.y);
    maxX = math.max(maxX, w.x);
    maxY = math.max(maxY, w.y);
  }
  stdout.writeln('lap ${length.toStringAsFixed(0)} units (${(length / Circuit.unitsPerMetre).toStringAsFixed(0)} m), '
      '${line.length} points, ${Circuit.waypoints().length} waypoints');
  stdout.writeln('tightest radius ${tightest.toStringAsFixed(0)} at ${line[at]}');
  stdout.writeln('closest wall to the line ${worst.toStringAsFixed(1)} (wants ${Circuit.wall + Circuit.wallThickness / 2}) at $worstAt');
  stdout.writeln('walls span x $minX..$maxX, y $minY..$maxY');
  stdout.writeln('grid ${Circuit.grid()}');
}
