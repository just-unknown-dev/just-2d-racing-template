# Top-down racing template

A top-down 2D racing game on `just_game_engine` and Box2D: three laps of Coral Bay against three computer cars, or a time trial against the ghost of your best lap, seen from above.

- **Cars** (`just_racing_kit`'s top-down half): each car is a Box2D body (`RigidBody2DComponent` with no gravity, a rounded box `Collider2DComponent`), so it bumps off walls and other cars; `TopDownCar2DComponent` and `TopDownCarSystem` give it its handling — an engine that pulls hardest from a standstill, brakes that reverse once stopped, drag, tyres that pull a slide back to the way the car points (less with the hand brake on, much less on the grass), steering that turns it the faster it rolls.
- **Drifts**: the hand brake held through a corner at speed swings the car round and charges a mini-turbo, fired when it is let go — a short one after 0.6 s, a long one after 1.4 s (the bar under the speed).
- **The race** (`RaceCar2DComponent`, `RaceSystem2D`): the countdown, laps counted at the line, places, the wrong way, the final lap, the flag, and a car stuck or lost put back on the road. The racing line is the scene's `RaceWaypoint2DComponent`s in order, the grid its `RaceGridSlot2DComponent`s, the laps and the track's name its `RaceTrack2DComponent`.
- **The computer's drivers** (`AiDriver2DSystem`): each keeps a lane of its own, eases to the inside of corners, moves over to pass, brakes for the corners it sees coming as hard as its grip and its turning allow, backs out when stuck; their pace follows each car's `skill`, and a little rubber band keeps the pack near you.
- **Time trial**: alone on the track, lap after lap. Each lap is recorded (`RaceRecorder2DSystem`); one faster than your best becomes the ghost — a see-through car driving your best lap beside you — and is saved on the device (`just_storage`, `lib/game/ghost_store.dart`), so it is there next time.
- **Camera** (`RaceCamera2D`): it leads the car the way it is going, so more road ahead shows the faster you go, and pulls back a little at speed. **C** turns the view with the car (the car always points up the screen) or keeps north up.
- **HUD** (`lib/game/game_view.dart`): your place and lap, the standings, the lap time, the last and the best, a map with every car on it; the speed, the drift's charge and the turbo; 3, 2, 1, GO!, FINAL LAP and WRONG WAY. **Esc** pauses: resume, restart, or switch to the other mode. The results show every car's time and best lap, and your laps.
- **Sound** (`lib/game/game_audio.dart`, every sound made by `tool/make_sounds.dart`): every car's engine, its note rising with its speed; your tyres squealing in a slide; the countdown's beeps and the green light; a lap, the last lap, the flag; a place gained; the wrong way; a mini-turbo; back on the road; knocks against walls and cars; the menus; music.

## The track

Coral Bay, 742 m, run clockwise: the start-finish straight past the grandstand, a long right-hander down the east side, then back west along the bottom with a loop up into the infield and round a hairpin, and up the west side. The road is 11 m wide with kerbs on every corner, gravel on their outside, grass beyond and a tyre wall all round. A lap is about 28 s for the fastest computer car.

## Controls

| | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Gas | W or ↑ | right trigger, A / Cross | GAS |
| Brake (stopped: reverse) | S or ↓ | left trigger, X / Square | BRAKE |
| Steer | A, D or ←, → | left stick, d-pad | ◀ ▶ |
| Drift (the hand brake) | Space | B / Circle, right shoulder | DRIFT |
| Back on the road | R | Select | RESET |
| The view turns with the car | C | left stick press | CAM |
| Pause | Esc or P | Start | II |

## Run

```
flutter run -d windows                              # the game
flutter run -d <android device>
flutter run -d chrome
flutter run -t lib/main_editor.dart -d windows      # the game with the editor
```

With the `just` tool (`ju` is the same): `just game run`, `just game run --editor`, `just game build windows`, `just check`.

## The editor

`lib/main_editor.dart` is the authoring entry point: the game with `just_game_engine_editor` over it, desktop only. Open `coral_bay` from the start card or the Scenes panel. The kit's module (`RacingModule`) puts its pieces — a car, a waypoint, a grid slot, a track — in a 2D scene's viewport menu and the Level Designer, with their icons in the scene tree. **Play** races the open scene's own cars (the game's module, `lib/editor/race_play_module.dart`): the countdown, the camera on your car, the laps; drive with the game's controls, **Stop** to put everything back. Move the waypoints to change the racing line, the slots to change the grid, the cars' `skill` to change their pace, the track's `laps`. **F1** hides and shows the editor.

The track's picture is sprites (`Track Art`), and its walls are two closed `Collider2DComponent` chains (`Left Wall`, `Right Wall`): reshape the track in `tool/track/circuit.dart` and make it again (below) to keep the picture, the walls and the line together.

The editor never ships: `lib/main.dart` never imports it (`test/release_imports_test.dart`), `lib/main_editor.dart` is the game outside a debug build (`test/main_editor_release_gate_test.dart`), the editor packages are dev dependencies, and after a release build `dart run tool/check_release_build.dart --platform windows` checks the build itself.

## The Asset Store

The shop button under the editor's transform tools (top right of the viewport), or Ctrl+Shift+G, opens the Asset Store; `just store ...` is the same in a terminal. The first-party packages are **linked** items (checkouts found through `pubspec_overrides.yaml`): the editor, the store's core and `just_racing_kit`. Items register through two generated files — never edit them: `lib/game/store_extensions.g.dart` and `lib/editor/store_modules.g.dart`. After changing the lockfile by hand: `dart run just_asset_store:just_plugin store generate`.

## Where things are

| | |
|---|---|
| `lib/main.dart` | the app: starts the game and shows it |
| `lib/main_editor.dart` | the editor over the game (debug builds; the game otherwise) |
| `lib/editor/editor_wiring.dart` | the editor's modules, wired again after each hot reload |
| `lib/editor/race_play_module.dart` | the game's own module: Play races the open scene |
| `lib/game/racing_game.dart` | the engine set up for 2D on Box2D, the kit's systems, races and time trials, pause |
| `lib/game/game_view.dart` | the view: the title, the HUD, the pause menu, the results |
| `lib/game/ghost_store.dart` | where the ghost is kept between runs |
| `lib/game/game_audio.dart` | the race's sounds |
| `assets/scenes/coral_bay.scene.json` | the circuit (written by `tool/make_track.dart`: running it again starts it over) |
| `assets/sprites/track/` | the circuit's picture in 15 sprites (`tool/make_art.dart`) |
| `assets/sprites/cars/` | the four liveries and the ghost (`tool/make_art.dart`) |
| `assets/input/game.input.json` | the controls, the on-screen buttons among them |
| `assets/audio/` | the sounds (`tool/make_sounds.dart`) |
| `tool/track/circuit.dart` | the circuit's shape, shared by the picture and the scene |

Make the assets again after changing the tools:

```
dart run tool/track/check_circuit.dart      # the lap's length, the tightest corner, the walls' clearance
dart run tool/make_art.dart                 # the track's sprites and the cars (--preview <file.png>: the whole track)
dart run tool/make_sounds.dart
flutter test tool/make_track.dart           # the scene
```

## Tests

```
flutter test                                  # headless on Box2D: the grid under the title, a computer lap, the
                                              # on-screen buttons (gas, steering, a drift's turbo, brake, reverse),
                                              # the walls, a race to the flag, the time trial's ghost saved and raced,
                                              # pause and restart; the release checks and the store files
flutter test integration_test -d windows      # a real window: build/race2d_title.png, race2d_countdown.png,
                                              # race2d_racing.png, race2d_rotate.png, race2d_paused.png,
                                              # race2d_results.png, race2d_ghost.png, race2d_touch.png
```

The kit's own tests (`JustGameEngine/just_game_engine_workspace/plugins/just_racing_kit`, `test/race_2d_test.dart`) cover the 2D racing line, a two-car race and respawns.

## Platforms

Windows is tested. Android, iOS, macOS, Linux and the web build from the same code but have not been tried; the web runs the physics in pure Dart where Box2D's native library is not available. On a touch screen the game draws its controls (`OnScreenControls`): steering on the left, GAS, BRAKE and DRIFT on the right, RESET, pause and CAM at the top. Phones are held sideways.
