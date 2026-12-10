// The game headless, on real Box2D: it boots with the circuit's cars on
// their grid under the title; the computer races a lap of it; the player
// drives from the on-screen buttons (gas, steering, a drift's mini-turbo,
// the brake and reverse); the tyre walls hold a car driven into them; a
// race ends with the standings; the time trial makes a ghost of a lap,
// saves it, races it on the next lap, and a new game finds it; pause stops
// the clock; the editor's Play races the open scene and Stop ends it.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:just_2d_racing_template/game/ghost_store.dart';
import 'package:just_2d_racing_template/game/racing_game.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_racing_kit/just_racing_kit.dart';

const _dt = 1 / 60;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<RacingGame> boot({MemoryGhostStore? ghosts}) async {
    final game = await RacingGame.start(run: false, ghosts: ghosts ?? MemoryGhostStore());
    addTearDown(game.dispose);
    return game;
  }

  /// Fixed steps, each followed by a rendered frame (the camera).
  void step(RacingGame game, {int frames = 60}) {
    for (var i = 0; i < frames; i++) {
      game.engine.input.update(_dt);
      game.engine.world
        ..update(_dt)
        ..frame(_dt, 1);
    }
  }

  /// Steps until [done] (at most [seconds] of the race).
  int stepUntil(RacingGame game, bool Function() done, {double seconds = 120}) {
    var frames = 0;
    while (!done() && frames < seconds / _dt) {
      step(game, frames: 1);
      frames++;
    }
    return frames;
  }

  RaceCar2DComponent car(Entity e) => e.getComponent<RaceCar2DComponent>()!;
  TransformComponent at(Entity e) => e.getComponent<TransformComponent>()!;

  test('it boots on Box2D with the four cars on their grid under the title', () async {
    final game = await boot();
    expect(game.engine.physics.runtimeType.toString(), 'Box2DPhysicsEngine');
    expect(game.screen.value, Screen.title);
    step(game);
    expect(game.state.phase, RacePhase.grid, reason: 'the race waits for the title');
    expect(game.state.line, isNotNull);
    expect(game.state.trackName, 'Coral Bay');
    expect(game.state.laps, 3);
    expect(game.state.line!.length / game.state.unitsPerMetre, closeTo(744, 5), reason: 'metres round');
    final cars = game.engine.world.query(const [RaceCar2DComponent]).toList();
    expect(cars, hasLength(4));
    expect(game.player, isNotNull);
    expect(car(game.player!).driver, RaceDriverKind.human);
    expect(car(game.player!).carId, 'coral');
    // Each car on its slot, facing along the straight (+X).
    for (final e in cars) {
      final slot = game.engine.world.findEntityByName('Slot ${car(e).grid}')!;
      expect(at(e).position.distanceTo(at(slot).position), lessThan(1));
      expect(at(e).angle, closeTo(0, 0.05));
    }
    // The walls and the picture are there.
    expect(game.engine.world.findEntityByName('Left Wall')!.getComponent<Collider2DComponent>()!.shape, Collider2DShape.chain);
    expect(game.engine.world.findEntityByName('Right Wall'), isNotNull);
    expect(game.engine.world.query(const [SpriteComponent]).length, greaterThanOrEqualTo(15 + 4));
    // The title's view stands still over the grid; the race's follows the
    // player.
    expect(game.camera.target, isNull);
    await game.startRace(RaceMode.race);
    expect(game.camera.target, same(game.player));
  });

  test('the computer races a lap of the circuit', () async {
    final game = await boot();
    await game.startRace(RaceMode.race);
    expect(game.screen.value, Screen.race);
    final respawns = <Entity>[];
    game.engine.world.events.on<RaceRespawnEvent>((e) => respawns.add(e.car));
    final ai = game.engine.world.query(const [RaceCar2DComponent]).where((e) => car(e).driver == RaceDriverKind.ai).toList();
    expect(ai, hasLength(3));
    // Three seconds of countdown, then a lap.
    final frames = stepUntil(game, () => ai.every((e) => car(e).lap >= 2), seconds: 90);
    for (final e in ai) {
      final c = car(e);
      expect(c.lap, greaterThanOrEqualTo(2), reason: '${c.displayName} after ${frames * _dt} s: ${c.progress} of ${game.state.line!.length}');
      // 744 m: about 30-45 s at the AI's pace.
      expect(c.lapTimes.first, inInclusiveRange(25, 55), reason: c.displayName);
    }
    expect(respawns.where(ai.contains), isEmpty, reason: 'the computer never needed putting back');
    // The best of them leads.
    expect(game.standings.first, isNot(same(game.player)), reason: 'the player never moved');
  });

  test('the player drives from the on-screen buttons', () async {
    final game = await boot();
    await game.startRace(RaceMode.race);
    final player = game.player!;
    final screen = game.engine.input.onScreen;
    // Held through the countdown: the car waits for the green light.
    screen.setButton('gas', true);
    step(game, frames: 120);
    expect(game.state.phase, RacePhase.countdown);
    expect(at(player).position.x, closeTo(game.engine.world.findEntityByName('Slot 0')!.getComponent<TransformComponent>()!.position.x, 1));
    stepUntil(game, () => game.state.phase == RacePhase.racing, seconds: 3);
    step(game, frames: 120);
    final drive = player.getComponent<TopDownCar2DComponent>()!;
    expect(drive.forwardSpeed, greaterThan(250), reason: 'two seconds of gas');
    expect(car(player).lap, 1, reason: 'over the line');
    // Steering right turns it clockwise (its angle goes up on a screen with
    // +Y down).
    final before = at(player).angle;
    screen.setButton('right', true);
    step(game, frames: 20);
    screen.setButton('right', false);
    expect(at(player).angle, greaterThan(before + 0.1));
    // A drift — the hand brake held through a turn at speed — charges a
    // mini-turbo, fired when it is let go.
    final boosts = <CarBoostEvent>[];
    game.engine.world.events.on<CarBoostEvent>(boosts.add);
    screen
      ..setButton('drift', true)
      ..setButton('right', true);
    step(game, frames: 48);
    expect(car(player).driftCharge, greaterThan(HumanDriver2DSystem.driftLevel1));
    screen
      ..setButton('drift', false)
      ..setButton('right', false);
    step(game, frames: 2);
    expect(boosts, hasLength(1));
    expect(drive.boostTime, greaterThan(0));
    step(game, frames: 60);
    // The brake stops it, and held on, reverses it.
    screen.setButton('gas', false);
    screen.setButton('brake', true);
    stepUntil(game, () => drive.forwardSpeed < 0, seconds: 6);
    expect(drive.forwardSpeed, lessThan(0));
    screen.setButton('brake', false);
  });

  test('the tyre walls hold a car driven into them', () async {
    final game = await boot();
    // Alone on the track, so nothing else is in the way.
    await game.startRace(RaceMode.timeTrial);
    stepUntil(game, () => game.state.phase == RacePhase.racing, seconds: 4);
    final player = game.player!;
    final line = game.state.line!;
    final race = car(player);
    for (final side in [-1.0, 1.0]) {
      // Where it is on the straight, turned square to the wall. (A car moved
      // far in one go is "lost" to the race and put back where it was, so
      // it stays where it is along the road.)
      final s = race.trackDistance;
      final p = line.offsetPoint(s, 0);
      at(player)
        ..position.setValues(p.x, p.y, 0)
        ..angle = line.yawAt(s) + side * math.pi / 2
        ..settlePrevious();
      player.getComponent<RigidBody2DComponent>()!
        ..setVelocity(Offset.zero)
        ..setAngularVelocity(0);
      game.engine.input.onScreen.setButton('gas', true);
      var worst = 0.0;
      for (var i = 0; i < 180; i++) {
        step(game, frames: 1);
        worst = math.max(worst, line.project(at(player).position).lateral * side);
      }
      game.engine.input.onScreen.setButton('gas', false);
      expect(worst, lessThan(214), reason: 'the wall stands 214 from the middle of the road (side $side)');
      expect(worst, greaterThan(160), reason: 'it did reach the wall (side $side)');
    }
  });

  test('the time trial makes a ghost of a lap, saves it, and races it', () async {
    final store = MemoryGhostStore();
    final game = await boot(ghosts: store);
    await game.startRace(RaceMode.timeTrial);
    expect(game.engine.world.query(const [RaceCar2DComponent]), hasLength(1), reason: 'alone on the track');
    expect(game.state.laps, RacingGame.timeTrialLaps);
    expect(game.ghost, isNotNull);
    expect(game.ghostLap, isNull);
    // The computer drives the player's car for the test.
    final player = game.player!;
    car(player).driver = RaceDriverKind.ai;
    stepUntil(game, () => car(player).lap >= 2, seconds: 90);
    expect(car(player).lap, 2);
    final ghost = game.ghostLap;
    expect(ghost, isNotNull, reason: 'the first lap is the best yet');
    expect(ghost!.time, closeTo(car(player).lapTimes.first, 1e-9));
    expect(ghost.tape.frames, greaterThan(ghost.time * 25));
    // Saved, and it reads back.
    await Future<void>.delayed(Duration.zero);
    expect(store.text, isNotNull);
    expect(GhostLap.decode(store.text!)!.time, closeTo(ghost.time, 1e-9));
    // On the next lap the ghost drives it, where the car drove a lap ago.
    step(game, frames: 120);
    expect(game.recorder.ghostVisible, isTrue);
    final g = at(game.ghost!).position;
    expect(game.state.line!.project(g).lateral.abs(), lessThan(120), reason: 'on the road');
    expect(g.distanceTo(at(player).position), lessThan(600), reason: 'about where the car is: it drives the same way');

    // A new game finds the saved ghost.
    final next = await boot(ghosts: MemoryGhostStore(store.text));
    expect(next.ghostLap?.time, closeTo(ghost.time, 1e-9));
    await next.startRace(RaceMode.timeTrial);
    expect(next.recorder.best?.time, closeTo(ghost.time, 1e-9));
  });

  test('pause stops the clock; restart and the other mode start afresh', () async {
    final game = await boot();
    await game.startRace(RaceMode.race);
    stepUntil(game, () => game.state.phase == RacePhase.racing, seconds: 4);
    game.togglePause();
    expect(game.isPaused, isTrue);
    expect(game.engine.time.timeScale, 0);
    game.togglePause();
    expect(game.isPaused, isFalse);
    expect(game.engine.time.timeScale, 1);
    await game.restart();
    expect(game.state.phase, RacePhase.countdown);
    expect(game.engine.world.query(const [RaceCar2DComponent]), hasLength(4));
    await game.startRace(RaceMode.timeTrial);
    expect(game.engine.world.query(const [RaceCar2DComponent]), hasLength(1));
    await game.startRace(RaceMode.race);
    expect(game.engine.world.query(const [RaceCar2DComponent]), hasLength(4), reason: 'the scene as saved');
    expect(game.state.laps, 3);
  });

  test('a race ends with the standings', () async {
    final game = await boot();
    await game.startRace(RaceMode.race);
    // Everyone driven by the computer, the player's car too.
    car(game.player!).driver = RaceDriverKind.ai;
    final human = game.player!;
    stepUntil(game, () => car(human).finished, seconds: 200);
    // The player's car was driven by the computer, so the race ends when all
    // four are home.
    stepUntil(game, () => game.state.phase == RacePhase.finished, seconds: 30);
    expect(game.state.phase, RacePhase.finished);
    expect(game.screen.value, Screen.results);
    final places = game.standings.map((e) => car(e).place).toList();
    expect(places, [1, 2, 3, 4]);
    for (final e in game.standings) {
      expect(car(e).lapTimes, hasLength(3));
    }
  });

  test("the editor's Play races the scene it has open, and Stop ends it", () async {
    // As lib/main_editor.dart boots it: no scene, not started; the editor
    // opens the scene.
    final game = await RacingGame.start(level: null, run: false, ghosts: MemoryGhostStore());
    addTearDown(game.dispose);
    expect(game.screen.value, Screen.none);
    await SceneLoader.loadAsset(game.engine.world, RacingGame.track);
    step(game, frames: 2);
    game.playScene();
    expect(game.screen.value, Screen.race);
    expect(game.engine.world.query(const [RaceCar2DComponent]), hasLength(4), reason: "the scene's own cars");
    final player = game.player!;
    expect(game.camera.target, same(player));
    game.engine.input.onScreen.setButton('gas', true);
    stepUntil(game, () => game.state.phase == RacePhase.racing, seconds: 4);
    step(game, frames: 60);
    game.engine.input.onScreen.setButton('gas', false);
    expect(player.getComponent<TopDownCar2DComponent>()!.forwardSpeed, greaterThan(150), reason: 'the player drives');
    game.stopScene();
    expect(game.screen.value, Screen.none);
    expect(game.camera.target, isNull);
    expect(game.player, isNull);
    expect(car(player).driver, RaceDriverKind.human);
  });
}
