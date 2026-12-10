import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_racing_kit/just_racing_kit.dart';

import 'game_audio.dart';
import 'ghost_store.dart';
import 'store_extensions.g.dart';

/// What is raced: the player against the computer's three cars over the
/// track's laps, or the player alone, lap after lap, against the ghost of
/// their best.
enum RaceMode { race, timeTrial }

/// What the game shows over the track.
enum Screen {
  /// Nothing: the editor, before Play.
  none,

  /// The title: the cars on the grid, the modes to pick.
  title,

  /// The race: the countdown, then the driving.
  race,

  /// The race is over: the standings.
  results,
}

/// The game: its engine, set up for a top-down race on Box2D, and the race
/// on the circuit — the countdown, the laps, the standings, the ghost.
///
/// The racing itself is the racing kit's top-down half
/// ([RacingKit.systems2D]): [RaceSystem2D] runs the rules, the cars drive on
/// [TopDownCarSystem] from [HumanDriver2DSystem] (the controls) or
/// [AiDriver2DSystem] (the computer), [RaceCamera2D] follows the player and
/// [RaceRecorder2DSystem] records the laps and plays the ghost. This class
/// starts races, pauses them and keeps the ghost.
final class RacingGame {
  RacingGame._(this.engine, this.ghosts, this.level);

  /// The circuit (tool/make_track.dart writes it; the editor reshapes it).
  static const String track = 'assets/scenes/coral_bay.scene.json';

  /// The game's controls.
  static const String inputAsset = 'assets/input/game.input.json';

  /// The see-through car the ghost is drawn with.
  static const String ghostSprite = 'assets/sprites/cars/car_ghost.png';

  /// Laps in a time trial: as many as the player likes.
  static const int timeTrialLaps = 99;

  /// The ground's colour: what shows past the edge of the track's picture.
  static const Color grass = Color(0xFF5A9B43);

  /// What the game teaches its engine: every component a scene can contain
  /// (the engine's own are always there).
  ///
  /// [storeExtensions] is what the installed Asset Store items teach the
  /// engine (lib/game/store_extensions.g.dart, generated from
  /// just_store.lock.json): out of the box the racing kit. A scene that
  /// uses a component with no definition refuses to load, naming it — so a
  /// game that adds its own components adds an extension for them here.
  static const extensions = <ContextExtension>[...storeExtensions];

  /// What the engine knows ([extensions]) and runs: of its own systems,
  /// the ones a 2-D game uses, physics on Box2D among them.
  static EngineConfig config() => const EngineConfig(
    extensions: extensions,
    defaultSystems: {
      DefaultSystem.input,
      DefaultSystem.physics,
      DefaultSystem.audio,
      DefaultSystem.rendering,
      DefaultSystem.sprites,
      DefaultSystem.cameras,
    },
  );

  /// The game's own systems: the racing kit's top-down half and the sounds
  /// of the race. A system the game adds goes here.
  static List<System> systems(RacingGame game) => [
    ...RacingKit.systems2D(sources: game._sources, seed: 3),
    GameAudioSystem(game),
  ];

  /// Adds those of [systems] whose kind the engine's world does not have
  /// yet. The editor calls this after a hot reload, so a system just added
  /// to the game runs without a restart.
  void addMissingSystems() {
    final running = {for (final s in engine.world.systems) s.runtimeType};
    for (final system in systems(this)) {
      if (!running.contains(system.runtimeType)) engine.world.addSystem(system);
    }
  }

  /// Builds the engine, loads the controls and the saved ghost, puts the
  /// cars of [level] on the grid under the title, and starts the engine
  /// (unless [run] is false: a test steps it itself, the editor starts it
  /// once it is attached). With [level] null no scene is loaded: the editor
  /// opens scenes itself, and its Play races the one open. [ghosts] is where
  /// the time trial's ghost is kept: the device's storage unless given.
  static Future<RacingGame> start({
    String? level = track,
    AssetBundle? bundle,
    GhostStore? ghosts,
    bool run = true,
  }) async {
    final engine = Engine(config: config());
    await engine.initialize();
    engine.physics.setGravity(0, 0); // seen from above: nothing falls
    engine.rendering.backgroundColor = grass;
    engine.input.loadAsset(await loadControls(bundle ?? rootBundle));
    try {
      await engine.input.attachGamepads();
    } on Object catch (e) {
      debugPrint('No gamepads: $e');
    }
    final game = RacingGame._(engine, ghosts ?? await GhostStore.standard(), level);
    systems(game).forEach(engine.world.addSystem);
    game._listen();
    game.ghostLap = await game.ghosts.load();
    if (level != null) await game.showTitle();
    if (run) engine.start();
    return game;
  }

  /// Reads the controls ([inputAsset]).
  static Future<InputActionAsset> loadControls(AssetBundle bundle) async =>
      InputActionAsset.parse(await bundle.loadString(inputAsset));

  /// The running engine.
  final Engine engine;

  /// Where the ghost is kept between runs.
  final GhostStore ghosts;

  /// The scene raced; null in the editor (the open scene is).
  final String? level;

  /// What shows over the track now.
  final ValueNotifier<Screen> screen = ValueNotifier(Screen.none);

  /// Whether the race is paused.
  final ValueNotifier<bool> paused = ValueNotifier(false);

  /// What is raced now (or was last).
  RaceMode mode = RaceMode.race;

  /// The player's car: the scene's first with a human driver (its first car
  /// when none has one).
  Entity? player;

  /// The ghost's see-through car, in a time trial.
  Entity? ghost;

  /// The best lap driven on this circuit, saved between runs: the ghost.
  GhostLap? ghostLap;

  /// The camera over the player's car (the engine's main camera).
  late final RaceCamera2D camera = RaceCamera2D(engine.camera.mainCamera)
    ..zoom = 1
    ..zoomOut = 0.22
    ..lead = 0.5
    ..maxLead = 240
    ..lag = 0.16;

  final List<InputSubscription> _input = [];
  final List<EventSubscription> _events = [];

  /// The race: its rules, phase, clock and standings.
  RaceSystem2D get race => engine.world.getSystem<RaceSystem2D>()!;

  /// The race's state.
  RaceState get state => race.state;

  /// The recorder: laps and the ghost.
  RaceRecorder2DSystem get recorder => engine.world.getSystem<RaceRecorder2DSystem>()!;

  /// The cars in the order they stand, the leader first.
  List<Entity> get standings => [
    for (final e in state.standings)
      if (e.isAlive && e.hasComponent<RaceCar2DComponent>()) e,
  ];

  /// The livery colour of the car [carId] (coral, teal, gold, violet), for
  /// the standings and the map.
  static Color colourOf(String carId) => switch (carId) {
    'teal' => const Color(0xFF2BB3A3),
    'gold' => const Color(0xFFF2C14E),
    'violet' => const Color(0xFF8C6BD6),
    _ => const Color(0xFFF5746F),
  };

  /// Every player's driving comes from the shared actions: every keyboard,
  /// pad and the on-screen buttons.
  List<(InputActions, String)> _sources(int player) => [(engine.input.actions, 'driver')];

  void _listen() {
    final actions = engine.input.actions;
    void on(String path, void Function() f) {
      final a = actions.tryAction(path);
      if (a != null) _input.add(a.onPerformed((_) => f()));
    }

    on('ui/pause', togglePause);
    // C: the view turns with the car, or keeps north up.
    on('driver/camera', () => camera.rotateWithCar = !camera.rotateWithCar);
    on('ui/confirm', () {
      if (screen.value == Screen.title) unawaited(startRace(RaceMode.race));
      if (screen.value == Screen.results) unawaited(startRace(mode));
    });
    _events.add(engine.world.events.on<RaceOverEvent>((_) => _over()));
    engine.world.getSystem<RaceCamera2DSystem>()!.cameras.add(camera);
  }

  /// The cars on the grid under the title; the race waits, and the view
  /// stands still over the grid ([frameGrid]).
  Future<void> showTitle() async {
    resume();
    if (level != null) await _load();
    _arrange(mode);
    camera.target = null;
    screen.value = Screen.title;
  }

  /// Under the title: the main camera still, the grid's cars at [focus] on
  /// a screen of [size] (logical pixels), a little closer than racing.
  void frameGrid(Size size, Offset focus) {
    final cars = engine.world.query(const [RaceCar2DComponent]);
    if (cars.isEmpty || size.isEmpty) return;
    var x = 0.0, y = 0.0;
    for (final e in cars) {
      final p = e.getComponent<TransformComponent>()!.position;
      x += p.x;
      y += p.y;
    }
    x /= cars.length;
    y /= cars.length;
    final zoom = camera.zoom * 1.15;
    engine.camera.mainCamera
      ..zoom = zoom
      ..rotation = 0
      ..position = Offset(x - (focus.dx - size.width / 2) / zoom, y - (focus.dy - size.height / 2) / zoom);
  }

  /// A new race of [mode] on the circuit: the scene as saved, the cars on
  /// the grid, the countdown.
  Future<void> startRace(RaceMode mode) async {
    this.mode = mode;
    resume();
    if (level != null) await _load();
    _arrange(mode);
    race.startCountdown();
    screen.value = Screen.race;
  }

  /// The same race again, from the grid.
  Future<void> restart() => startRace(mode);

  /// The editor's Play: a race of the open scene's own cars, as they are.
  void playScene() {
    mode = RaceMode.race;
    resume();
    _arrange(RaceMode.race);
    race.startCountdown();
    screen.value = Screen.race;
  }

  /// Back from [playScene]: nothing driven or followed, and the player's
  /// car the player's again.
  void stopScene() {
    resume();
    _handedOver?.driver = RaceDriverKind.human;
    _handedOver = null;
    camera
      ..target = null
      ..cut();
    _clearRecorder();
    race
      ..restart()
      ..autoStart = false;
    player = null;
    ghost = null;
    screen.value = Screen.none;
  }

  Future<void> _load() async {
    final world = engine.world;
    _handedOver = null;
    _clearRecorder();
    player = null;
    ghost = null;
    world.destroyAllEntities();
    await SceneLoader.loadAsset(world, level!);
  }

  void _clearRecorder() => recorder
    ..replay = null
    ..replayRigs = const []
    ..recordRace = false
    ..ghostCar = null
    ..ghost = null
    ..best = null
    ..onBest = null;

  /// The scene's cars made ready for [mode]: the player found (and in a
  /// time trial left alone on the track), the laps set, the race back on
  /// the grid, the camera on the player, the ghost made.
  void _arrange(RaceMode mode) {
    final world = engine.world;
    int grid(Entity e) => e.getComponent<RaceCar2DComponent>()!.grid;
    final cars = world.query(const [RaceCar2DComponent]).toList()..sort((a, b) => grid(a).compareTo(grid(b)));
    Entity? human;
    for (final e in cars) {
      if (e.getComponent<RaceCar2DComponent>()!.driver == RaceDriverKind.human) {
        human = e;
        break;
      }
    }
    human ??= cars.isEmpty ? null : cars.first;
    if (mode == RaceMode.timeTrial) {
      for (final e in cars) {
        if (!identical(e, human)) world.destroyEntity(e);
      }
    }
    player = human;
    final trackEntities = world.query(const [RaceTrack2DComponent]);
    final track = trackEntities.isEmpty ? null : trackEntities.first.getComponent<RaceTrack2DComponent>();
    if (mode == RaceMode.timeTrial) track?.laps = timeTrialLaps;
    race
      ..restart()
      ..autoStart = false;
    state.laps = track?.laps ?? 3;
    camera
      ..target = human
      ..cut();
    _clearRecorder();
    ghost = null;
    if (mode == RaceMode.timeTrial && human != null) {
      final g = world.createEntityWithComponents([
        TransformComponent(position: Vector3(-10000, -10000, 0)),
        SpriteComponent(spritePath: ghostSprite, pixelArt: true),
        LayerComponent(zOrder: 5),
      ], name: 'Ghost');
      ghost = g;
      recorder
        ..ghostCar = human
        ..ghost = g
        ..best = ghostLap
        ..onBest = (lap) {
          ghostLap = lap;
          unawaited(ghosts.save(lap));
        };
    }
  }

  /// The race is over: the standings show, and the player's car drives
  /// itself round while they read them.
  void _over() {
    final car = player?.getComponent<RaceCar2DComponent>();
    if (car != null && car.driver == RaceDriverKind.human) {
      car.driver = RaceDriverKind.ai;
      _handedOver = car;
    }
    if (screen.value == Screen.race) screen.value = Screen.results;
  }

  // The player's car, driving itself after the flag.
  RaceCar2DComponent? _handedOver;

  /// Whether the race is paused.
  bool get isPaused => paused.value;

  /// Stops the clock (the screen keeps drawing); only during a race.
  void pause() {
    if (screen.value != Screen.race || paused.value) return;
    engine.time.timeScale = 0;
    paused.value = true;
  }

  /// Starts the clock again.
  void resume() {
    engine.time.timeScale = 1;
    paused.value = false;
  }

  /// [pause] or [resume].
  void togglePause() => paused.value ? resume() : pause();

  /// Fits the view to a screen [size] (logical pixels): about the same
  /// stretch of road on a phone as on a monitor.
  void fitView(Size size) {
    if (size.isEmpty) return;
    camera.zoom = (size.shortestSide / 820).clamp(0.4, 1.6);
  }

  /// Stops the game and lets everything go.
  Future<void> dispose() async {
    for (final s in _input) {
      s.cancel();
    }
    for (final s in _events) {
      s.cancel();
    }
    _input.clear();
    _events.clear();
    await engine.dispose();
  }
}
