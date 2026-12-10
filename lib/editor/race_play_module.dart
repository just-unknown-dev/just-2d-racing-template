// The game's own editor module: the editor's Play races the open scene.
//
// Pressing Play in the editor runs the world as the game does; this module
// hears it (onPlayStateChanged) and starts a race of the scene's own cars
// as they stand — the countdown, the camera on the player's car, the laps.
// Stop puts them back where the scene has them (the editor restores the
// scene) and lets the camera go.
//
// Developer-only, like everything under lib/editor/: lib/main.dart never
// imports it (test/release_imports_test.dart checks), so none of it ships.
//
// ignore_for_file: depend_on_referenced_packages

import 'package:flutter/material.dart';
import 'package:just_game_engine_editor/just_game_engine_editor.dart';

import '../game/racing_game.dart';

/// Play races the open scene's cars.
class RacePlayModule extends EditorModule {
  /// Races through [game].
  RacePlayModule(this.game);

  /// The game edited: Play races the scene's cars through it.
  final RacingGame game;

  @override
  String get id => 'just_2d_racing_template.race';

  @override
  String get name => 'Race';

  @override
  IconData? get icon => Icons.sports_score;

  @override
  // Play races the scene's own cars; Stop puts them back.
  void onPlayStateChanged(bool playing) => playing ? game.playScene() : game.stopScene();
}
