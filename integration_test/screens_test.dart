// The game in a real window, drawing the track and racing on Box2D:
//   flutter test integration_test -d windows
// It shows the title over the grid (build/race2d_title.png), the countdown
// (build/race2d_countdown.png), the race under way with its HUD
// (build/race2d_racing.png), the view turning with the car
// (build/race2d_rotate.png), the pause menu (build/race2d_paused.png), the
// results (build/race2d_results.png), a time trial against the ghost
// (build/race2d_ghost.png), and the on-screen buttons a phone gets
// (build/race2d_touch.png). The computer drives the player's car so the
// race gets somewhere.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:just_2d_racing_template/game/game_view.dart';
import 'package:just_2d_racing_template/game/ghost_store.dart';
import 'package:just_2d_racing_template/game/racing_game.dart';
import 'package:just_2d_racing_template/main.dart';
import 'package:just_game_engine/widgets.dart' show OnScreenVisibility;
import 'package:just_racing_kit/just_racing_kit.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the title, the race, the pause menu, the results and the ghost are drawn', (tester) async {
    final game = (await tester.runAsync(() => RacingGame.start(ghosts: MemoryGhostStore())))!;
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(key: key, child: RacingApp(game: game)));

    Future<void> wait(int frames) async {
      for (var i = 0; i < frames; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    /// Time for the sprites to load (they decode off the frame).
    Future<void> load() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
        await wait(2);
      }
    }

    /// [seconds] of the race at once, not drawn.
    void fastForward(double seconds) {
      for (var i = 0; i < seconds * 60; i++) {
        game.engine.world.update(1 / 60);
      }
    }

    Future<void> shot(String name) async {
      await wait(3);
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = (await tester.runAsync(() => boundary.toImage()))!;
      final png = (await tester.runAsync(() => image.toByteData(format: ui.ImageByteFormat.png)))!;
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        File('build/$name.png').writeAsBytesSync(png.buffer.asUint8List());
      }
      // ignore: avoid_print
      print('SHOT $name ${image.width}x${image.height} ${game.screen.value} ${game.state.phase} clock ${game.state.clock.toStringAsFixed(1)}');
    }

    void computerDrives() => game.player!.getComponent<RaceCar2DComponent>()!.driver = RaceDriverKind.ai;

    await load();
    expect(game.screen.value, Screen.title);
    await shot('race2d_title');

    await tester.runAsync(() => game.startRace(RaceMode.race));
    await load();
    await wait(20);
    expect(game.state.phase, RacePhase.countdown);
    await shot('race2d_countdown');

    computerDrives();
    fastForward(3 + 16);
    await wait(30);
    expect(game.state.phase, RacePhase.racing);
    await shot('race2d_racing');

    game.camera.rotateWithCar = true;
    await wait(60);
    await shot('race2d_rotate');
    game.camera.rotateWithCar = false;

    game.pause();
    await wait(10);
    expect(game.isPaused, isTrue);
    await shot('race2d_paused');
    game.resume();

    fastForward(150);
    for (var i = 0; i < 60 && game.screen.value != Screen.results; i++) {
      fastForward(5);
    }
    await wait(20);
    expect(game.screen.value, Screen.results);
    await shot('race2d_results');

    // A time trial: a lap to make the ghost, then into the next lap with it.
    await tester.runAsync(() => game.startRace(RaceMode.timeTrial));
    await load();
    computerDrives();
    final car = game.player!.getComponent<RaceCar2DComponent>()!;
    for (var i = 0; i < 120 && car.lap < 2; i++) {
      fastForward(1);
    }
    expect(game.ghostLap, isNotNull);
    // The player brakes a little, so the ghost draws ahead.
    game.player!.getComponent<RaceCar2DComponent>()!.skill = 0.6;
    fastForward(14);
    await load();
    expect(game.recorder.ghostVisible, isTrue);
    await shot('race2d_ghost');

    // A phone's buttons, on a fresh race.
    await tester.runAsync(() => game.startRace(RaceMode.race));
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Scaffold(body: GameView(game: game, touchControls: OnScreenVisibility.always)),
        ),
      ),
    );
    await load();
    fastForward(3.5);
    await wait(20);
    await shot('race2d_touch');

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(game.dispose);
  });
}
