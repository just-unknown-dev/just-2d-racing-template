// A top-down racing game on just_game_engine: three laps of Coral Bay
// against three computer cars, or a time trial against the ghost of your
// best lap — the shipped entry point.
//
// Deliberately does NOT import just_game_engine_editor. The editor is a
// developer tool; keeping it out of this file's import graph is what
// guarantees none of it can reach a release build
// (test/release_imports_test.dart checks). To design tracks instead, run
// the other entry point:
//
//     flutter run -t lib/main_editor.dart -d windows
//
// 2-D, drawn with Flutter's canvas, on Box2D: it runs on Windows, macOS,
// Linux, Android, iOS and the web.
import 'dart:async';

import 'package:flutter/material.dart';

import 'game/game_view.dart';
import 'game/racing_game.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RacingApp());
}

/// The app around the game.
class RacingApp extends StatefulWidget {
  /// The app showing [game] — or, when it is null, starting the game
  /// itself ([RacingGame.start]) and showing it once it runs.
  const RacingApp({super.key, this.game});

  /// A game already running, shown as it is: the caller started it and
  /// disposes it (tests). Null to start one here.
  final RacingGame? game;

  @override
  State<RacingApp> createState() => _RacingAppState();
}

class _RacingAppState extends State<RacingApp> {
  /// The game this app started, which it disposes; null when it was given
  /// one, or before it is running.
  RacingGame? _started;
  bool _disposed = false;

  RacingGame? get _game => widget.game ?? _started;

  @override
  void initState() {
    super.initState();
    if (widget.game == null) unawaited(_start());
  }

  Future<void> _start() async {
    final game = await RacingGame.start();
    if (_disposed) {
      await game.dispose();
      return;
    }
    setState(() => _started = game);
  }

  @override
  void dispose() {
    _disposed = true;
    final started = _started;
    if (started != null) unawaited(started.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    return MaterialApp(
      title: 'Top-Down Racing',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFFF5746F), brightness: Brightness.dark),
      home: Scaffold(
        backgroundColor: RacingGame.grass,
        body: game == null ? const _Loading() : GameView(game: game),
      ),
    );
  }
}

/// Shown while the game starts: the engine, the controls and the track.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF07070F),
    child: Center(child: CircularProgressIndicator(color: Color(0xFFF5746F))),
  );
}
