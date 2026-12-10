import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_racing_kit/just_racing_kit.dart';

import 'racing_game.dart';

/// The game's sound files (made by `dart run tool/make_sounds.dart`).
abstract final class GameSounds {
  static String path(String name) => 'assets/audio/$name.wav';

  static const engine = 'engine';
  static const skid = 'skid';
  static const music = 'music';

  /// Every one-shot, loaded before the first is needed.
  static const oneShots = [
    'countdown_beep',
    'countdown_go',
    'lap',
    'final_lap',
    'finish',
    'wrong_way',
    'position_up',
    'boost',
    'respawn',
    'bump',
    'ui_move',
    'ui_select',
    'pause',
  ];
}

/// A looping sound kept going while it is heard, its volume and pitch
/// followed.
final class _Loop {
  _Loop(this.path);

  final String path;
  String? id;
  bool starting = false;

  // Stopped while it was still starting: its id, when it comes, is let go.
  bool dead = false;
  double volume = 0, pitch = 1;
  double _sentVolume = -1, _sentPitch = -1;
}

/// The race's sounds: every car's engine, its note rising with its speed
/// (the player's loudest, the others by how near they are); the player's
/// tyres squealing in a slide; a call for each moment of the race — the
/// countdown, the green light, a lap, the last lap, the flag, a place
/// gained, the wrong way, a mini-turbo, back on the road; a knock when a
/// car hits a wall or another car; and the music.
class GameAudioSystem extends System implements PerFrame {
  /// The sounds of [game].
  GameAudioSystem(this.game) {
    priority = SystemPriorities.audio;
  }

  /// The game.
  final RacingGame game;

  @override
  List<Type> get requiredComponents => const [TransformComponent, RaceCar2DComponent, TopDownCar2DComponent];

  Engine get _engine => game.engine;

  final Map<Entity, _Loop> _engines = Map.identity();
  final Map<Entity, _Loop> _skids = Map.identity();
  final Map<Entity, Offset> _velocity = Map.identity();
  final Map<Entity, double> _lastKnock = Map.identity();
  final List<EventSubscription> _subs = [];
  double _clock = 0;
  bool _music = false;

  @override
  void onAddedToWorld() {
    void on<T extends GameEvent>(void Function(T e) f) => _subs.add(world.events.on<T>(f));
    on<RaceCountdownEvent>((_) => _play('countdown_beep', 0.7));
    on<RaceStartEvent>((_) => _play('countdown_go', 0.8));
    on<RaceLapEvent>((e) {
      if (_isPlayer(e.car)) _play(e.finalLap ? 'final_lap' : 'lap', 0.75);
    });
    on<RaceFinishEvent>((e) {
      if (_isPlayer(e.car)) _play('finish', 0.85);
    });
    on<RacePlaceEvent>((e) {
      if (_isPlayer(e.car) && e.to < e.from) _play('position_up', 0.5);
    });
    on<RaceWrongWayEvent>((e) {
      if (_isPlayer(e.car) && e.wrongWay) _play('wrong_way', 0.6);
    });
    on<RaceRespawnEvent>((e) {
      if (_isPlayer(e.car)) _play('respawn', 0.6);
    });
    on<CarBoostEvent>((e) => _play('boost', _isPlayer(e.car) ? 0.8 : _closeness(e.car) * 0.5));
    on<CollisionEnter2DEvent>(_knock);
    unawaited(_engine.audio.preload([for (final s in [...GameSounds.oneShots, GameSounds.engine, GameSounds.skid]) GameSounds.path(s)]));
  }

  @override
  void onRemovedFromWorld() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _stopAll();
    if (_music) unawaited(_engine.music.stop());
    _music = false;
  }

  bool _isPlayer(Entity car) => identical(car, game.player);

  /// 1 under the camera, 0 a screen and a half away.
  double _closeness(Entity e) {
    final p = e.getComponent<TransformComponent>()?.position;
    if (p == null) return 0;
    final c = game.camera.centre;
    final d = math.sqrt((p.x - c.dx) * (p.x - c.dx) + (p.y - c.dy) * (p.y - c.dy));
    return (1 - d / 1400).clamp(0.0, 1.0);
  }

  bool get _racing => game.screen.value == Screen.race || game.screen.value == Screen.results;

  /// A one-shot, while there is a race to hear.
  void _play(String name, double volume) {
    if (!_racing || volume <= 0.01) return;
    unawaited(_engine.sfx.play(GameSounds.path(name), volume: volume.clamp(0.0, 1.0)));
  }

  /// A short sound for the menus.
  void ui(String name, {double volume = 0.6}) => unawaited(_engine.sfx.play(GameSounds.path(name), volume: volume));

  /// A car hit something: a knock as loud as it hit, as near as it is.
  void _knock(CollisionEnter2DEvent e) {
    final a = e.entityA, b = e.entityB;
    final carA = a.hasComponent<RaceCar2DComponent>(), carB = b.hasComponent<RaceCar2DComponent>();
    if (!carA && !carB) return;
    final va = _velocity[a] ?? Offset.zero, vb = _velocity[b] ?? Offset.zero;
    final rel = va - vb;
    final closing = (rel.dx * e.normal.dx + rel.dy * e.normal.dy).abs();
    if (closing < 60) return;
    for (final x in [a, b]) {
      if (_clock - (_lastKnock[x] ?? -1) < 0.15) return;
    }
    _lastKnock[a] = _lastKnock[b] = _clock;
    final near = (_isPlayer(a) || _isPlayer(b)) ? 1.0 : _closeness(carA ? a : b);
    _play('bump', near * ((closing - 60) / 360).clamp(0.2, 1.0));
  }

  @override
  void update(double deltaTime) {
    _clock += deltaTime;
    forEach((e) {
      final rigid = e.getComponent<RigidBody2DComponent>();
      if (rigid != null) _velocity[e] = rigid.linearVelocity;
    });
    _velocity.removeWhere((e, _) => !e.isAlive);
    _lastKnock.removeWhere((e, _) => !e.isAlive);
    // The music, under every screen but the editor's.
    final music = game.screen.value != Screen.none;
    if (music != _music) {
      _music = music;
      unawaited(music ? _engine.music.play(GameSounds.path(GameSounds.music), volume: 0.4, fadeIn: true) : _engine.music.stop(fadeOut: true));
    }
  }

  @override
  void frame(double deltaTime, double alpha) {
    final screen = game.screen.value;
    final hear = screen != Screen.none;
    final quiet = game.isPaused;
    forEach((e) {
      final drive = e.getComponent<TopDownCar2DComponent>()!;
      final player = _isPlayer(e);
      // Behind the title only the player's car idles.
      final heard = hear && (player || _racing);
      final loop = _engines[e] ??= _Loop(GameSounds.path(GameSounds.engine));
      final top = math.max(1.0, drive.topSpeed);
      final pitch = 0.55 + 1.25 * (drive.forwardSpeed.abs() / top).clamp(0.0, 1.3) + (drive.boostTime > 0 ? 0.12 : 0);
      loop.pitch += (pitch - loop.pitch) * (1 - math.exp(-deltaTime * 10));
      final throttle = drive.throttle.abs();
      loop.volume = !heard || quiet
          ? 0
          : player
          ? 0.3 + 0.3 * throttle
          : _closeness(e) * (0.18 + 0.12 * throttle);
      _drive(loop, e);
      if (player) {
        final skid = _skids[e] ??= _Loop(GameSounds.path(GameSounds.skid));
        final slide = drive.skidding && !drive.offRoad ? (drive.slip.abs() / (top * 0.35)).clamp(0.35, 1.0) : 0.0;
        final want = !heard || quiet ? 0.0 : slide * 0.5;
        skid
          ..volume = skid.volume + (want - skid.volume) * (1 - math.exp(-deltaTime * 14))
          ..pitch = 0.92 + slide * 0.16;
        _drive(skid, e);
      }
    });
    for (final map in [_engines, _skids]) {
      map.removeWhere((e, loop) {
        if (e.isAlive && (map == _engines || _isPlayer(e))) return false;
        _stop(loop);
        return true;
      });
    }
  }

  void _drive(_Loop loop, Entity e) {
    final sfx = _engine.sfx;
    final id = loop.id;
    if (id == null) {
      // Started once it is heard; quiet ones wait.
      if (loop.starting || loop.volume <= 0.01) return;
      loop.starting = true;
      unawaited(
        sfx.play(loop.path, loop: true, volume: loop.volume, pitch: loop.pitch).then((id) {
          loop
            ..id = id
            ..starting = false
            .._sentVolume = loop.volume
            .._sentPitch = loop.pitch;
          if (loop.dead || !e.isAlive) {
            if (id != null) unawaited(_engine.sfx.stop(id));
            loop.id = null;
          }
        }),
      );
      return;
    }
    if ((loop.volume - loop._sentVolume).abs() > 0.02) {
      loop._sentVolume = loop.volume;
      unawaited(sfx.setVolume(id, loop.volume));
    }
    if ((loop.pitch - loop._sentPitch).abs() > 0.015) {
      loop._sentPitch = loop.pitch;
      unawaited(sfx.setPitch(id, loop.pitch));
    }
  }

  void _stop(_Loop loop) {
    loop.dead = true;
    final id = loop.id;
    loop.id = null;
    if (id != null) unawaited(_engine.sfx.stop(id));
  }

  void _stopAll() {
    for (final l in [..._engines.values, ..._skids.values]) {
      _stop(l);
    }
    _engines.clear();
    _skids.clear();
  }
}
