import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:just_game_engine/just_game_engine.dart' show Entity, GameWidget, TransformComponent, Vector3;
import 'package:just_game_engine/widgets.dart' show OnScreenControls, OnScreenVisibility;
import 'package:just_racing_kit/just_racing_kit.dart';

import 'game_audio.dart';
import 'racing_game.dart';

const _coral = Color(0xFFF5746F);
const _ink = Color(0xFF07070F);
const _panel = Color(0xB807070F);
const _figures = [FontFeature.tabularFigures()];

/// From this wide (logical pixels), the title stands beside the grid.
const double _besideWidth = 820;

/// The game on screen: the track seen from above, and over it the title
/// (pick a race or a time trial), the HUD while racing — the place, the
/// lap, the times, the standings and a map; the speed, the drift's charge
/// and the turbo; the countdown, the last lap, the wrong way — the pause
/// menu (resume, restart, the other mode), and the results with every car's
/// time. Touch screens get the on-screen buttons the controls' asset
/// places.
class GameView extends StatefulWidget {
  /// Shows [game]; [touchControls] says when the on-screen buttons show.
  const GameView({super.key, required this.game, this.touchControls = OnScreenVisibility.touchPlatforms});

  /// The running game.
  final RacingGame game;

  /// When the on-screen buttons show: on phones and tablets unless told.
  final OnScreenVisibility touchControls;

  @override
  State<GameView> createState() => _GameViewState();
}

class _GameViewState extends State<GameView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;

  RacingGame get game => widget.game;

  bool get _touch =>
      widget.touchControls == OnScreenVisibility.always ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    // The HUD follows the race every frame.
    _ticker = createTicker((_) {
      if (mounted) setState(() {});
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _ui(String sound) => game.engine.world.getSystem<GameAudioSystem>()?.ui(sound);

  void _start(RaceMode mode) {
    _ui('ui_select');
    unawaited(game.startRace(mode));
  }

  @override
  Widget build(BuildContext context) {
    final engine = game.engine;
    final screen = game.screen.value;
    final padding = MediaQuery.paddingOf(context);
    final inset = EdgeInsets.fromLTRB(16 + padding.left, 16 + padding.top, 16 + padding.right, 16 + padding.bottom);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        game.fitView(size);
        // The title beside the grid when there is room, over it when not.
        final beside = size.width >= _besideWidth;
        if (screen == Screen.title) {
          final left = inset.left + _TitleCard.width;
          game.frameGrid(size, Offset(beside ? (left + size.width) / 2 : size.width / 2, size.height * 0.5));
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            GameWidget(engine: engine),
            if (screen == Screen.race || screen == Screen.results) ..._hud(inset),
            if (screen == Screen.race && !game.isPaused) ...[
              OnScreenControls(input: engine.input, visibility: widget.touchControls, color: Colors.white),
              if (!_touch)
                Positioned(
                  top: inset.top,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: _RoundButton(icon: Icons.pause_rounded, tooltip: 'Pause (Esc)', onPressed: () {
                      _ui('pause');
                      game.pause();
                    }),
                  ),
                ),
            ],
            if (screen == Screen.title) _TitleCard(game: game, onStart: _start, touch: _touch, beside: beside),
            if (screen == Screen.race && game.isPaused)
              _PauseMenu(
                game: game,
                touch: _touch,
                onResume: () {
                  _ui('ui_select');
                  game.resume();
                },
                onRestart: () => _start(game.mode),
                onSwitch: () => _start(game.mode == RaceMode.race ? RaceMode.timeTrial : RaceMode.race),
              ),
            if (screen == Screen.results) _Results(game: game, onStart: _start),
          ],
        );
      },
    );
  }

  /// The HUD over the race.
  List<Widget> _hud(EdgeInsets inset) {
    final player = game.player;
    final car = player?.getComponent<RaceCar2DComponent>();
    final drive = player?.getComponent<TopDownCar2DComponent>();
    if (player == null || car == null || drive == null) return const [];
    final state = game.state;
    final race = game.mode == RaceMode.race;
    final racing = state.phase == RacePhase.racing;
    final lapTime = racing && car.lap >= 1 && !car.finished ? state.clock - car.lapStart : 0.0;
    final best = race ? car.bestLap : (game.ghostLap?.time ?? 0);
    final results = game.screen.value == Screen.results;
    return [
      // The place, the lap and the standings, top left.
      Positioned(
        left: inset.left,
        top: inset.top,
        child: IgnorePointer(
          child: _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (race)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_ordinal(car.place == 0 ? 1 : car.place), style: const TextStyle(color: _coral, fontSize: 40, fontWeight: FontWeight.w900, height: 1)),
                      Text(' / ${game.standings.length}', style: const TextStyle(color: Colors.white60, fontSize: 18, fontWeight: FontWeight.w700)),
                    ],
                  )
                else
                  const Text('TIME TRIAL', style: TextStyle(color: _coral, fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 2)),
                const SizedBox(height: 4),
                Text(
                  race ? 'LAP ${car.lap.clamp(1, state.laps)} / ${state.laps}' : 'LAP ${math.max(1, car.lap)}',
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 1.5),
                ),
                if (race) ...[
                  const SizedBox(height: 10),
                  for (final (i, e) in game.standings.indexed) _StandingRow(place: i + 1, car: e, player: identical(e, player)),
                ],
              ],
            ),
          ),
        ),
      ),
      // The times and the map, top right, under the engine's FPS counter.
      Positioned(
        right: inset.right,
        top: inset.top + 32,
        child: IgnorePointer(
          child: _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                _TimeRow(label: 'TIME', seconds: lapTime, big: true, zero: true),
                _TimeRow(label: 'LAST', seconds: car.lastLap),
                _TimeRow(label: race ? 'BEST' : 'GHOST', seconds: best, highlight: best > 0 && best == car.lastLap),
                const SizedBox(height: 10),
                SizedBox(width: 176, height: 106, child: CustomPaint(painter: _MapPainter(game))),
              ],
            ),
          ),
        ),
      ),
      // The speed, the drift and the turbo, bottom middle.
      if (!results)
        Positioned(
          left: 0,
          right: 0,
          bottom: inset.bottom,
          child: IgnorePointer(child: Center(child: _Speedo(car: car, drive: drive, unitsPerMetre: state.unitsPerMetre))),
        ),
      // The countdown, the green light, the last lap, the wrong way.
      if (!results) IgnorePointer(child: _Callout(state: state, car: car)),
    ];
  }
}

String _ordinal(int n) => switch (n % 100) {
  11 || 12 || 13 => '${n}th',
  _ => switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  },
};

/// [seconds] as m:ss.cc ("-:--.--" for none).
String formatTime(double seconds) {
  if (seconds <= 0) return '-:--.--';
  final cs = (seconds * 100).round();
  final m = cs ~/ 6000, s = (cs ~/ 100) % 60, c = cs % 100;
  return '$m:${s.toString().padLeft(2, '0')}.${c.toString().padLeft(2, '0')}';
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(10)),
    child: Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 12), child: child),
  );
}

class _StandingRow extends StatelessWidget {
  const _StandingRow({required this.place, required this.car, required this.player});

  final int place;
  final Entity car;
  final bool player;

  @override
  Widget build(BuildContext context) {
    final c = car.getComponent<RaceCar2DComponent>()!;
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 16,
            child: Text('$place', style: TextStyle(color: player ? _coral : Colors.white54, fontWeight: FontWeight.w800, fontSize: 13)),
          ),
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: RacingGame.colourOf(c.carId), borderRadius: BorderRadius.circular(3)),
          ),
          const SizedBox(width: 8),
          Text(
            c.displayName.toUpperCase(),
            style: TextStyle(color: player ? Colors.white : Colors.white70, fontWeight: player ? FontWeight.w800 : FontWeight.w600, fontSize: 13, letterSpacing: 1),
          ),
        ],
      ),
    );
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({required this.label, required this.seconds, this.big = false, this.highlight = false, this.zero = false});

  final String label;
  final double seconds;
  final bool big, highlight;

  /// Whether no time reads 0:00.00 (a clock not yet running) rather than
  /// none.
  final bool zero;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
      const SizedBox(width: 10),
      SizedBox(
        width: big ? 116 : 84,
        child: Text(
          zero && seconds <= 0 ? '0:00.00' : formatTime(seconds),
          textAlign: TextAlign.right,
          style: TextStyle(
            color: highlight ? _coral : Colors.white,
            fontSize: big ? 26 : 16,
            fontWeight: big ? FontWeight.w900 : FontWeight.w700,
            fontFeatures: _figures,
          ),
        ),
      ),
    ],
  );
}

/// The speed in km/h, the drift's charge filling towards a mini-turbo, and
/// the turbo when it fires.
class _Speedo extends StatelessWidget {
  const _Speedo({required this.car, required this.drive, required this.unitsPerMetre});

  final RaceCar2DComponent car;
  final TopDownCar2DComponent drive;
  final double unitsPerMetre;

  @override
  Widget build(BuildContext context) {
    final kmh = (drive.forwardSpeed.abs() / unitsPerMetre * 3.6).round();
    final charge = (car.driftCharge / HumanDriver2DSystem.driftLevel2).clamp(0.0, 1.0);
    final level = car.driftCharge >= HumanDriver2DSystem.driftLevel2
        ? 2
        : car.driftCharge >= HumanDriver2DSystem.driftLevel1
        ? 1
        : 0;
    final boosting = drive.boostTime > 0;
    return _Panel(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              SizedBox(
                width: 76,
                child: Text(
                  '$kmh',
                  textAlign: TextAlign.right,
                  style: TextStyle(color: boosting ? _coral : Colors.white, fontSize: 36, fontWeight: FontWeight.w900, height: 1, fontFeatures: _figures),
                ),
              ),
              const SizedBox(width: 6),
              const Text('km/h', style: TextStyle(color: Colors.white60, fontSize: 13, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 140,
            height: 6,
            child: CustomPaint(painter: _ChargePainter(boosting ? 1 : charge, boosting ? Colors.white : (level == 2 ? _coral : const Color(0xFFF2C14E)), car.driftSide != 0 || boosting)),
          ),
          const SizedBox(height: 3),
          Text(
            boosting ? 'TURBO' : (level > 0 ? 'DRIFT ×$level' : 'DRIFT'),
            style: TextStyle(color: boosting || level > 0 ? _coral : Colors.white38, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 2),
          ),
        ],
      ),
    );
  }
}

class _ChargePainter extends CustomPainter {
  _ChargePainter(this.value, this.color, this.active);

  final double value;
  final Color color;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(size.height / 2);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, r), Paint()..color = Colors.white12);
    if (value > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.width * value, size.height), r),
        Paint()..color = active ? color : color.withValues(alpha: 0.4),
      );
    }
    // The two marks: the first and the second mini-turbo.
    final mark = Paint()..color = _ink;
    final x = size.width * HumanDriver2DSystem.driftLevel1 / HumanDriver2DSystem.driftLevel2;
    canvas.drawRect(Rect.fromLTWH(x - 1, 0, 2, size.height), mark);
  }

  @override
  bool shouldRepaint(_ChargePainter old) => old.value != value || old.color != color || old.active != active;
}

/// The big words in the middle: 3, 2, 1, GO!, FINAL LAP, WRONG WAY.
class _Callout extends StatelessWidget {
  const _Callout({required this.state, required this.car});

  final RaceState state;
  final RaceCar2DComponent car;

  @override
  Widget build(BuildContext context) {
    String? text;
    var color = Colors.white;
    var size = 72.0;
    var fade = 1.0;
    if (state.phase == RacePhase.countdown) {
      final n = state.countdown.ceil();
      text = '$n';
      final into = n - state.countdown; // 0 → 1 through the second
      size = 120 - into * 30;
      fade = (1.6 - into).clamp(0.0, 1.0);
    } else if (state.phase == RacePhase.racing && state.clock < 1) {
      text = 'GO!';
      color = _coral;
      size = 110;
      fade = (1.5 - state.clock * 1.5).clamp(0.0, 1.0);
    } else if (car.wrongWay) {
      text = 'WRONG WAY';
      color = _coral;
      size = 54;
      fade = (state.clock * 3).floor().isEven ? 1 : 0.35;
    } else if (state.phase == RacePhase.racing && car.lap == state.laps && state.laps > 1 && !car.finished && state.clock - car.lapStart < 2.2) {
      text = 'FINAL LAP';
      color = _coral;
      size = 54;
      fade = (2.2 - (state.clock - car.lapStart)).clamp(0.0, 1.0);
    }
    if (text == null) return const SizedBox.shrink();
    return Align(
      alignment: const Alignment(0, -0.35),
      child: Opacity(
        opacity: fade,
        child: Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: size,
            fontWeight: FontWeight.w900,
            letterSpacing: 3,
            shadows: const [Shadow(color: _ink, blurRadius: 0, offset: Offset(0, 4)), Shadow(color: Color(0x8807070F), blurRadius: 18)],
          ),
        ),
      ),
    );
  }
}

/// The circuit small, every car on it, the player's ringed, the ghost
/// pale.
class _MapPainter extends CustomPainter {
  _MapPainter(this.game);

  final RacingGame game;

  static TrackLine? _lineFor;
  static List<Offset> _points = const [];

  @override
  void paint(Canvas canvas, Size size) {
    final line = game.state.line;
    if (line == null) return;
    if (!identical(line, _lineFor)) {
      _lineFor = line;
      final out = Vector3.zero();
      _points = [
        for (var i = 0; i < 180; i++)
          () {
            line.offsetPoint(line.length * i / 180, 0, out);
            return Offset(out.x, out.y);
          }(),
      ];
    }
    var minX = double.infinity, minY = double.infinity, maxX = -double.infinity, maxY = -double.infinity;
    for (final p in _points) {
      minX = math.min(minX, p.dx);
      maxX = math.max(maxX, p.dx);
      minY = math.min(minY, p.dy);
      maxY = math.max(maxY, p.dy);
    }
    const pad = 6.0;
    final k = math.min((size.width - pad * 2) / math.max(1, maxX - minX), (size.height - pad * 2) / math.max(1, maxY - minY));
    final ox = (size.width - (maxX - minX) * k) / 2, oy = (size.height - (maxY - minY) * k) / 2;
    Offset at(double x, double y) => Offset(ox + (x - minX) * k, oy + (y - minY) * k);
    final path = Path()..addPolygon([for (final p in _points) at(p.dx, p.dy)], true);
    canvas
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeJoin = StrokeJoin.round
          ..color = Colors.white24,
      )
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF4C505A),
      );
    // The start line.
    final start = _points.first, next = _points[1];
    final d = next - start;
    final n = Offset(-d.dy, d.dx) / math.max(1e-6, d.distance);
    canvas.drawLine(at(start.dx, start.dy) + n * 5, at(start.dx, start.dy) - n * 5, Paint()
      ..color = Colors.white
      ..strokeWidth = 2);
    // The ghost, then the cars, the player's last (on top).
    final g = game.ghost;
    if (g != null && g.isAlive && game.recorder.ghostVisible) {
      final p = g.getComponent<TransformComponent>()!.position;
      canvas.drawCircle(at(p.x, p.y), 3.5, Paint()..color = const Color(0xCCD8F1FF));
    }
    final player = game.player;
    for (final e in [...game.standings.reversed.where((e) => !identical(e, player)), ?player]) {
      if (!e.isAlive) continue;
      final p = e.getComponent<TransformComponent>()!.position;
      final c = e.getComponent<RaceCar2DComponent>();
      final dot = at(p.x, p.y);
      if (identical(e, player)) canvas.drawCircle(dot, 6, Paint()..color = Colors.white);
      canvas.drawCircle(dot, identical(e, player) ? 4.2 : 3.6, Paint()..color = RacingGame.colourOf(c?.carId ?? ''));
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) => true;
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.tooltip, required this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: _panel,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: Padding(padding: const EdgeInsets.all(8), child: Icon(icon, color: Colors.white, size: 22)),
      ),
    ),
  );
}

/// A wide menu button: coral when it is the main choice.
class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.label, required this.onPressed, this.detail, this.primary = false, this.autofocus = false});

  final String label;
  final String? detail;
  final VoidCallback onPressed;
  final bool primary, autofocus;

  @override
  Widget build(BuildContext context) => FilledButton(
    autofocus: autofocus,
    style: FilledButton.styleFrom(
      backgroundColor: primary ? _coral : Colors.white.withValues(alpha: 0.1),
      foregroundColor: primary ? _ink : Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ).copyWith(
      side: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? const BorderSide(color: Colors.white, width: 2) : BorderSide.none),
    ),
    onPressed: onPressed,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2.5, fontSize: 15)),
        if (detail != null) ...[
          const SizedBox(height: 3),
          Text(detail!, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5, color: (primary ? _ink : Colors.white).withValues(alpha: 0.7))),
        ],
      ],
    ),
  );
}

/// A card in the middle of the screen, the track dimmed behind it.
class _Card extends StatelessWidget {
  const _Card({required this.children, this.width = 440, this.alignment = Alignment.center, this.dim = 0.45});

  final List<Widget> children;
  final double width;
  final Alignment alignment;
  final double dim;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _ink.withValues(alpha: dim),
    child: SafeArea(
      child: Align(
        alignment: alignment,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: _ink.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white10),
              ),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

String _controls(bool touch) => touch
    ? 'GAS and BRAKE (stopped: reverse) · ◀ ▶ steer · DRIFT through a corner, let go for a turbo · '
          'RESET back on the road · CAM turns the view with the car · II pause'
    : 'W / ↑ gas · S / ↓ brake, stopped: reverse · A D / ← → steer · Space drift through a corner, '
          'let go for a turbo · R back on the road · C turn the view with the car · Esc pause · '
          'or a gamepad';

class _TitleCard extends StatelessWidget {
  const _TitleCard({required this.game, required this.onStart, required this.touch, required this.beside});

  /// Its width, logical pixels.
  static const double width = 440;

  final RacingGame game;
  final void Function(RaceMode mode) onStart;
  final bool touch;

  /// Whether it stands at the left, the grid beside it; else in the middle.
  final bool beside;

  @override
  Widget build(BuildContext context) {
    final state = game.state;
    final metres = state.line == null ? 0 : (state.line!.length / state.unitsPerMetre).round();
    final best = game.ghostLap?.time;
    return _Card(
      width: width,
      alignment: beside ? Alignment.centerLeft : Alignment.center,
      dim: beside ? 0.12 : 0.45,
      children: [
        const Text(
          'TOP-DOWN RACING',
          textAlign: TextAlign.center,
          style: TextStyle(color: _coral, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 4),
        ),
        const SizedBox(height: 6),
        Text(
          '${state.trackName.isEmpty ? 'THE CIRCUIT' : state.trackName.toUpperCase()}${metres > 0 ? '  ·  $metres m' : ''}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 2),
        ),
        const SizedBox(height: 22),
        _MenuButton(
          label: 'RACE',
          detail: '${_lapsOf(game)} laps against three computer cars',
          primary: true,
          autofocus: true,
          onPressed: () => onStart(RaceMode.race),
        ),
        const SizedBox(height: 10),
        _MenuButton(
          label: 'TIME TRIAL',
          detail: best == null ? 'Set a lap, then race its ghost' : 'Race the ghost of your best: ${formatTime(best)}',
          onPressed: () => onStart(RaceMode.timeTrial),
        ),
        const SizedBox(height: 18),
        Text(_controls(touch), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 11.5, height: 1.5)),
      ],
    );
  }

  static int _lapsOf(RacingGame game) {
    final tracks = game.engine.world.query(const [RaceTrack2DComponent]);
    return tracks.isEmpty ? game.state.laps : tracks.first.getComponent<RaceTrack2DComponent>()!.laps;
  }
}

class _PauseMenu extends StatelessWidget {
  const _PauseMenu({required this.game, required this.touch, required this.onResume, required this.onRestart, required this.onSwitch});

  final RacingGame game;
  final bool touch;
  final VoidCallback onResume, onRestart, onSwitch;

  @override
  Widget build(BuildContext context) {
    final race = game.mode == RaceMode.race;
    return _Card(
      width: 400,
      children: [
        const Text('PAUSED', textAlign: TextAlign.center, style: TextStyle(color: _coral, fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 4)),
        const SizedBox(height: 20),
        _MenuButton(label: 'RESUME', primary: true, autofocus: true, onPressed: onResume),
        const SizedBox(height: 10),
        _MenuButton(label: 'RESTART', detail: race ? 'Back to the grid' : 'A fresh run, the ghost kept', onPressed: onRestart),
        const SizedBox(height: 10),
        _MenuButton(
          label: race ? 'TIME TRIAL' : 'RACE',
          detail: race ? 'Alone, against the ghost of your best lap' : 'Against three computer cars',
          onPressed: onSwitch,
        ),
        const SizedBox(height: 18),
        Text(_controls(touch), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 11.5, height: 1.5)),
      ],
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({required this.game, required this.onStart});

  final RacingGame game;
  final void Function(RaceMode mode) onStart;

  @override
  Widget build(BuildContext context) {
    final player = game.player;
    final mine = player?.getComponent<RaceCar2DComponent>();
    const head = TextStyle(color: Colors.white38, fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 1.5);
    final rows = game.standings;
    final bestLap = mine == null || mine.lapTimes.isEmpty ? 0.0 : mine.lapTimes.reduce(math.min);
    return _Card(
      width: 480,
      children: [
        Text(
          mine == null ? 'RESULTS' : '${_ordinal(mine.place)} PLACE',
          textAlign: TextAlign.center,
          style: const TextStyle(color: _coral, fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 4),
        ),
        const SizedBox(height: 4),
        Text(
          '${game.state.trackName.toUpperCase()}  ·  ${game.state.laps} LAPS',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 2),
        ),
        const SizedBox(height: 18),
        Table(
          columnWidths: const {0: FixedColumnWidth(34), 1: FlexColumnWidth(), 2: FixedColumnWidth(100), 3: FixedColumnWidth(90)},
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            const TableRow(
              children: [
                Text('POS', style: head),
                Text('DRIVER', style: head),
                Text('TIME', textAlign: TextAlign.right, style: head),
                Text('BEST LAP', textAlign: TextAlign.right, style: head),
              ],
            ),
            for (final (i, e) in rows.indexed)
              () {
                final c = e.getComponent<RaceCar2DComponent>()!;
                final me = identical(e, player);
                final style = TextStyle(
                  color: me ? Colors.white : Colors.white70,
                  fontWeight: me ? FontWeight.w900 : FontWeight.w600,
                  fontSize: 15,
                  fontFeatures: _figures,
                );
                return TableRow(
                  decoration: me ? BoxDecoration(color: _coral.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(6)) : null,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
                      child: Text('${i + 1}', style: style.copyWith(color: me ? _coral : null)),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(color: RacingGame.colourOf(c.carId), borderRadius: BorderRadius.circular(3)),
                        ),
                        const SizedBox(width: 10),
                        Text(c.displayName.toUpperCase(), style: style.copyWith(letterSpacing: 1)),
                      ],
                    ),
                    Text(formatTime(c.finishTime), textAlign: TextAlign.right, style: style),
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Text(formatTime(c.bestLap), textAlign: TextAlign.right, style: style.copyWith(fontSize: 13)),
                    ),
                  ],
                );
              }(),
          ],
        ),
        if (mine != null && mine.lapTimes.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('YOUR LAPS', style: head),
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              for (final (i, t) in mine.lapTimes.indexed)
                Text(
                  '${i + 1}  ${formatTime(t)}',
                  style: TextStyle(
                    color: t == bestLap ? _coral : Colors.white70,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    fontFeatures: _figures,
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(child: _MenuButton(label: 'RACE AGAIN', primary: true, autofocus: true, onPressed: () => onStart(RaceMode.race))),
            const SizedBox(width: 10),
            Expanded(child: _MenuButton(label: 'TIME TRIAL', onPressed: () => onStart(RaceMode.timeTrial))),
          ],
        ),
      ],
    );
  }
}
