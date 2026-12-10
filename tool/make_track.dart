// Writes the circuit's scene, assets/scenes/coral_bay.scene.json, and the
// play order, assets/scenes/scenes.json, from tool/track/circuit.dart: the
// picture's sprites (tool/make_art.dart draws them), the racing line's
// waypoints, the grid, the two walls and the four cars on the grid, car 0
// the player's. Components are saved through the engine's own definitions,
// so the file is exactly what the game and the editor read. It needs
// Flutter, hence the test runner:
//
//   flutter test tool/make_track.dart
//
// Once the track has been reshaped in the editor, writing it again starts
// it over.
//
// World units, +Y down; 16 make a metre. A car faces +X at angle 0.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_racing_kit/just_racing_kit.dart';

import 'track/circuit.dart';

final List<(String, String?, List<Component>)> _entities = [];

void _add(String name, List<Component> components, {String? parent}) => _entities.add((name, parent, components));

/// The cars: file, name on the leaderboard, how well the computer drives it.
const _cars = [
  ('coral', 'You', 1.0),
  ('teal', 'Teal', 0.92),
  ('gold', 'Gold', 0.86),
  ('violet', 'Violet', 0.8),
];

void _track() {
  _add('Track', [
    TransformComponent(),
    RaceTrack2DComponent(
      laps: 3,
      trackName: Circuit.name,
      // The road and most of its kerbs: wider than that is the grass.
      halfWidth: Circuit.halfWidth + 6,
      unitsPerMetre: Circuit.unitsPerMetre,
    ),
  ]);
  // The picture, behind everything, three world units to its pixel.
  _add('Track Art', [TransformComponent(), LayerComponent(layerId: 'background', layer: LevelLayers.background)]);
  for (final c in Circuit.chunks()) {
    _add(
      'Art ${c.file.replaceAll('.png', '').replaceAll('track_', '')}',
      [
        TransformComponent(
          position: Vector3(c.centre.x, c.centre.y, 0),
          scale: Vector3(Circuit.artScale.toDouble(), Circuit.artScale.toDouble(), 1),
        ),
        SpriteComponent(spritePath: 'assets/sprites/track/${c.file}', pixelArt: true),
        LayerComponent(layerId: 'background', layer: LevelLayers.background),
      ],
      parent: 'Track Art',
    );
  }
  _add('Racing Line', [TransformComponent()]);
  final points = Circuit.waypoints();
  for (var i = 0; i < points.length; i++) {
    _add('Waypoint $i', [
      TransformComponent(position: Vector3(points[i].x, points[i].y, 0)),
      RaceWaypoint2DComponent(order: i),
    ], parent: 'Racing Line');
  }
  _add('Grid', [TransformComponent()]);
  final grid = Circuit.grid();
  for (var i = 0; i < grid.length; i++) {
    final (p, angle) = grid[i];
    _add('Slot $i', [
      TransformComponent(position: Vector3(p.x, p.y, 0), angle: angle),
      RaceGridSlot2DComponent(slot: i),
    ], parent: 'Grid');
  }
  // The tyre walls: a closed line each side, the cars bounce off.
  final (left, right) = Circuit.walls();
  for (final (name, points) in [('Left Wall', left), ('Right Wall', right)]) {
    _add(name, [
      TransformComponent(),
      RigidBody2DComponent(bodyType: Body2DType.static, friction: 0.1, restitution: 0.3),
      Collider2DComponent(
        shape: Collider2DShape.chain,
        points: [for (final p in points) Offset(p.x, p.y)],
        loop: true,
        thickness: Circuit.wallThickness,
      ),
    ]);
  }
}

void _carsOnGrid() {
  final grid = Circuit.grid();
  for (var i = 0; i < _cars.length; i++) {
    final (id, name, skill) = _cars[i];
    final (p, angle) = grid[i];
    _add('Car $i', [
      TransformComponent(position: Vector3(p.x, p.y, 0), angle: angle),
      SpriteComponent(spritePath: 'assets/sprites/cars/car_$id.png', pixelArt: true),
      LayerComponent(zOrder: 10 + i),
      // Box2D keeps the collisions; TopDownCarSystem sets its velocity.
      RigidBody2DComponent(
        mass: 1,
        gravityScale: 0,
        linearDamping: 0,
        angularDamping: 0,
        friction: 0.1,
        restitution: 0.3,
        canSleep: false,
        continuousCollision: true,
      ),
      Collider2DComponent(size: Vector2(64, 34), cornerRadius: 8),
      TopDownCar2DComponent(),
      RaceCar2DComponent(
        driver: i == 0 ? RaceDriverKind.human : RaceDriverKind.ai,
        carId: id,
        displayName: name,
        skill: skill,
        grid: i,
      ),
    ]);
  }
}

void main() {
  test('writes the circuit and the play order', () {
    final context = EngineContext(extensions: [BuiltInComponents.extension])..install(RacingKit.extension);
    _track();
    _carsOnGrid();
    final scene = {
      'version': SceneFormat.current,
      'name': 'coral_bay',
      'mode': '2d',
      'entities': [
        for (final (name, parent, components) in _entities)
          {
            'name': name,
            'parentName': parent,
            'components': [for (final c in components) context.definitions.encode(c)!],
          },
      ],
    };
    const encoder = JsonEncoder.withIndent('  ');
    Directory('assets/scenes').createSync(recursive: true);
    File('assets/scenes/coral_bay.scene.json').writeAsStringSync('${encoder.convert(scene)}\n');
    File('assets/scenes/scenes.json').writeAsStringSync('${encoder.convert({'scenes': ['coral_bay']})}\n');

    // What was written loads: the waypoints under the racing line, the
    // cars on the grid.
    final world = World(context: context)..initialize();
    addTearDown(world.dispose);
    final loaded = SceneLoader.load(
      world,
      jsonDecode(File('assets/scenes/coral_bay.scene.json').readAsStringSync()) as Map<String, dynamic>,
    );
    expect(loaded, hasLength(_entities.length));
    expect(world.query(const [RaceWaypoint2DComponent]), hasLength(Circuit.waypoints().length));
    expect(world.query(const [RaceCar2DComponent]), hasLength(4));
    for (final c in Circuit.chunks()) {
      expect(File('assets/sprites/track/${c.file}').existsSync(), isTrue, reason: 'run tool/make_art.dart first');
    }
  });
}
