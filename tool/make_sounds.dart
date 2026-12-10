// Writes the game's sounds into assets/audio/, every one synthesised here,
// so the template carries no audio file nobody can make again:
//
// - engine.wav, a loop the game pitches by each car's speed;
// - skid.wav, a loop of squealing tyres, as loud as the slide;
// - the race's calls: countdown_beep, countdown_go, lap, final_lap, finish,
//   wrong_way, position_up, boost, respawn and bump (a car into a wall or
//   another car);
// - the menus' ui_move, ui_select and pause;
// - music.wav, a 16-bar loop under the race.
//
//   dart run tool/make_sounds.dart
//
// 16-bit mono PCM WAV, which every platform's audio decodes. A loop ends
// exactly where it starts — a note's tail runs on round to the beginning —
// so it repeats without a click. The same code always makes the same files.
// All CC0 (see LICENSES.md).
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const _rate = 44100;
const _musicRate = 22050;

void main() {
  Directory('assets/audio').createSync(recursive: true);
  _write('engine', _engine(), peak: 0.7, loop: true);
  _write('skid', _skid(), peak: 0.6, loop: true);
  _write('countdown_beep', _tone(const [(660.0, 0.0, 0.2)], wave: _Wave.square, release: 0.07), peak: 0.55);
  _write('countdown_go', _tone(const [(1320.0, 0.0, 0.5), (660.0, 0.0, 0.5)], wave: _Wave.square, release: 0.2), peak: 0.65);
  _write('lap', _tone(const [(784.0, 0.0, 0.12), (1174.66, 0.1, 0.35)], release: 0.12), peak: 0.6);
  _write(
    'final_lap',
    _tone(const [(659.25, 0.0, 0.1), (880.0, 0.09, 0.1), (1318.51, 0.18, 0.1), (880.0, 0.3, 0.1), (1318.51, 0.39, 0.45)], release: 0.12),
    peak: 0.65,
  );
  _write('finish', _finish(), peak: 0.75);
  _write('wrong_way', _tone(const [(220.0, 0.0, 0.18), (220.0, 0.26, 0.18)], wave: _Wave.square, release: 0.03), peak: 0.5);
  _write('position_up', _tone(const [(987.77, 0.0, 0.06), (1318.51, 0.05, 0.14)], release: 0.06), peak: 0.45);
  _write('boost', _boost(), peak: 0.6);
  _write('respawn', _tone(const [(523.25, 0.0, 0.08), (783.99, 0.07, 0.08), (1046.5, 0.14, 0.08), (1567.98, 0.21, 0.3)], release: 0.1), peak: 0.5);
  _write('bump', _bump(), peak: 0.85);
  _write('ui_move', _tone(const [(1760.0, 0.0, 0.035)], release: 0.015), peak: 0.35);
  _write('ui_select', _tone(const [(880.0, 0.0, 0.06), (1318.51, 0.06, 0.12)], wave: _Wave.square, release: 0.05), peak: 0.45);
  _write('pause', _tone(const [(659.25, 0.0, 0.08), (440.0, 0.08, 0.16)], wave: _Wave.square, release: 0.06), peak: 0.45);
  _write('music', _music(), rate: _musicRate, peak: 0.6, loop: true);
}

// ── Loops ──────────────────────────────────────────────────────────────────

/// An engine turning over: a 90 Hz note rich in harmonics, each firing a
/// little pulse, some rasp. One second, whole cycles of everything, so it
/// loops; the game raises its pitch with the car's speed.
Float64List _engine() {
  final out = _buffer(1);
  final r = math.Random(1);
  const f = 90.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / _rate;
    var v = 0.0;
    for (var h = 1; h <= 14; h++) {
      // Louder low down, a bump round the 4th and 6th harmonics.
      final a = (1 / h) * (h == 4 || h == 6 ? 1.6 : 1);
      v += a * math.sin(2 * math.pi * f * h * t + h * 0.7);
    }
    // The firings: a throb at half the note.
    final throb = 0.75 + 0.25 * math.sin(2 * math.pi * f / 2 * t);
    out[i] = v * throb;
  }
  // Rasp: noise, band-passed round 700 Hz, run twice round so it wraps.
  final rasp = _loopFilter(_noise(out.length, r), 700, 1.2);
  for (var i = 0; i < out.length; i++) {
    out[i] += rasp[i] * 0.9;
  }
  return _loopLowPass(out, 2600);
}

/// Tyres squealing: a wavering high note over hiss. One second, whole
/// cycles, so it loops.
Float64List _skid() {
  final out = _buffer(1);
  final r = math.Random(2);
  var phase = 0.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / _rate;
    // 1250 Hz, wavering 6 times a second: whole cycles over the second.
    final hz = 1250 + 60 * math.sin(2 * math.pi * 6 * t);
    phase += 2 * math.pi * hz / _rate;
    out[i] = math.sin(phase) * 0.55 + math.sin(phase * 2.02) * 0.12;
  }
  final hiss = _loopFilter(_noise(out.length, r), 2400, 2.5);
  for (var i = 0; i < out.length; i++) {
    out[i] = out[i] * (0.8 + 0.2 * math.sin(2 * math.pi * 11 * i / _rate)) + hiss[i] * 1.2;
  }
  return out;
}

// ── One-shots ──────────────────────────────────────────────────────────────

enum _Wave { sine, square }

/// Notes ([hz], start s, length s) of a chime: a sine (and its octave,
/// softly) or a soft square, each decaying over [release] after it ends.
Float64List _tone(List<(double, double, double)> notes, {_Wave wave = _Wave.sine, double release = 0.1}) {
  var end = 0.0;
  for (final (_, start, length) in notes) {
    end = math.max(end, start + length + release * 5);
  }
  final out = _buffer(end);
  for (final (hz, start, length) in notes) {
    final from = (start * _rate).round();
    for (var i = from; i < out.length; i++) {
      final t = (i - from) / _rate;
      final env = t < 0.004 ? t / 0.004 : (t < length ? 1.0 : math.exp(-(t - length) / release));
      if (env < 1e-4 && t > length) break;
      final p = 2 * math.pi * hz * t;
      final v = switch (wave) {
        _Wave.sine => math.sin(p) + 0.3 * math.sin(2 * p) + 0.1 * math.sin(3 * p),
        // A square's first few odd harmonics: bright, not harsh.
        _Wave.square => math.sin(p) + math.sin(3 * p) / 3 + math.sin(5 * p) / 5 + math.sin(7 * p) / 7,
      };
      out[i] += v * env;
    }
  }
  return out;
}

/// The chequered flag: a rising arpeggio and a held major chord.
Float64List _finish() {
  final notes = <(double, double, double)>[
    (523.25, 0.0, 0.1),
    (659.25, 0.1, 0.1),
    (783.99, 0.2, 0.1),
    (1046.5, 0.3, 0.12),
    (783.99, 0.45, 0.08),
    for (final hz in const [523.25, 659.25, 783.99, 1046.5]) (hz, 0.55, 0.9),
  ];
  return _tone(notes, wave: _Wave.square, release: 0.35);
}

/// A turbo kicking in: a rush of air rising, and a rising whine.
Float64List _boost() {
  final r = math.Random(3);
  final out = _buffer(0.7);
  final band = _BandPass();
  var phase = 0.0;
  for (var i = 0; i < out.length; i++) {
    final t = i / _rate;
    final k = t / 0.7;
    final env = t < 0.03 ? t / 0.03 : math.exp(-(t - 0.03) / 0.25);
    final air = band.next(r.nextDouble() * 2 - 1, 500 + 3200 * k, 2.2);
    phase += 2 * math.pi * (300 + 900 * k) / _rate;
    out[i] = (air * 1.6 + math.sin(phase) * 0.35) * env;
  }
  return out;
}

/// A knock: a low thud falling away, and a scrape of noise.
Float64List _bump() {
  final r = math.Random(4);
  final out = _buffer(0.3);
  for (var i = 0; i < out.length; i++) {
    final t = i / _rate;
    out[i] = math.sin(2 * math.pi * 75 * t * (1 - t * 1.2)) * math.exp(-t / 0.07);
  }
  final crack = _onePoleLow(_noise(out.length, r), 1800);
  for (var i = 0; i < out.length; i++) {
    final t = i / _rate;
    out[i] += crack[i] * math.exp(-t / 0.03) * 2.2;
  }
  return out;
}

// ── Music ──────────────────────────────────────────────────────────────────

/// Sixteen bars at 150 beats a minute in A minor: a kick on every beat, a
/// snare on two and four, hats between; a bass on the chord's root; an
/// arpeggio; and a square lead. Notes are written round the loop, so a tail
/// at the end rings on into the start.
Float64List _music() {
  const sixteenth = _musicRate ~/ 10; // 150 bpm: 0.1 s
  const bars = 16;
  final out = Float64List(bars * 16 * sixteenth);
  final r = math.Random(5);
  double midi(int m) => 440 * math.pow(2, (m - 69) / 12).toDouble();

  void note(int at, double seconds, double hz, double volume, double Function(double phase) wave, {double release = 0.08}) {
    final len = ((seconds + release * 4) * _musicRate).round();
    for (var i = 0; i < len; i++) {
      final t = i / _musicRate;
      final env = (t < 0.006 ? t / 0.006 : 1.0) * (t < seconds ? 1.0 : math.exp(-(t - seconds) / release));
      out[(at + i) % out.length] += wave(hz * t) * env * volume;
    }
  }

  double pulse(double p, double duty) => (p - p.floor()) < duty ? 1.0 : -1.0;
  double triangle(double p) => 4 * ((p - p.floor()) - 0.5).abs() - 1;

  // The chords, a bar each: their notes (the root first).
  const chords = <List<int>>[
    [57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62], // Am F C G
    [57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62],
    [53, 57, 60], [55, 59, 62], [52, 55, 59], [57, 60, 64], // F G Em Am
    [53, 57, 60], [55, 59, 62], [52, 56, 59], [52, 56, 59], // F G E E
  ];
  // The lead: (sixteenth in the bar, sixteenths long, note) per bar.
  const lead = <List<(int, int, int)>>[
    [(0, 2, 76), (2, 2, 74), (4, 2, 72), (6, 2, 74), (8, 4, 76), (12, 4, 72)],
    [(0, 2, 69), (2, 2, 72), (4, 4, 77), (8, 2, 76), (10, 2, 74), (12, 4, 72)],
    [(0, 2, 72), (2, 2, 74), (4, 2, 76), (6, 2, 79), (8, 4, 76), (12, 4, 72)],
    [(0, 4, 74), (4, 2, 71), (6, 2, 74), (8, 6, 79)],
    [(0, 2, 76), (2, 2, 74), (4, 2, 72), (6, 2, 74), (8, 4, 76), (12, 4, 81)],
    [(0, 2, 81), (2, 2, 79), (4, 4, 77), (8, 2, 76), (10, 2, 74), (12, 4, 72)],
    [(0, 2, 72), (2, 2, 74), (4, 2, 76), (6, 2, 79), (8, 4, 84), (12, 4, 79)],
    [(0, 2, 74), (2, 2, 76), (4, 2, 77), (6, 2, 79), (8, 8, 83)],
    [(0, 6, 81), (6, 2, 79), (8, 4, 77), (12, 4, 76)],
    [(0, 6, 74), (6, 2, 76), (8, 8, 79)],
    [(0, 4, 79), (4, 4, 76), (8, 4, 71), (12, 4, 76)],
    [(0, 12, 72), (12, 4, 76)],
    [(0, 4, 77), (4, 4, 81), (8, 8, 84)],
    [(0, 4, 83), (4, 4, 79), (8, 8, 74)],
    [(0, 8, 80), (8, 8, 76)],
    [(0, 4, 71), (4, 4, 74), (8, 4, 76), (12, 4, 80)],
  ];

  for (var bar = 0; bar < bars; bar++) {
    final start = bar * 16 * sixteenth;
    final chord = chords[bar];
    for (var s = 0; s < 16; s++) {
      final at = start + s * sixteenth;
      // Drums.
      if (s % 4 == 0) _kick(out, at);
      if (s == 4 || s == 12) _snare(out, at, r);
      if (s % 2 == 1) _hat(out, at, r, s % 4 == 3 ? 0.16 : 0.1);
      // The bass: the root in eighths, up an octave on the off-beats.
      if (s % 2 == 0) {
        final root = chord[0] - 24 + (s % 4 == 2 ? 12 : 0);
        note(at, 0.16, midi(root), 0.5, triangle, release: 0.03);
      }
      // The arpeggio: up and down the chord an octave up, softly.
      const order = [0, 1, 2, 1];
      note(at, 0.05, midi(chord[order[s % 4]] + 12), 0.07, (p) => pulse(p, 0.5), release: 0.04);
    }
    for (final (from, length, m) in lead[bar]) {
      note(start + from * sixteenth, length * 0.1 - 0.02, midi(m), 0.2, (p) => pulse(p, 0.25), release: 0.06);
    }
  }
  return _loopLowPass(out, 5200, rate: _musicRate);
}

void _kick(Float64List out, int at) {
  final len = (0.2 * _musicRate).round();
  var phase = 0.0;
  for (var i = 0; i < len; i++) {
    final t = i / _musicRate;
    phase += 2 * math.pi * (50 + 110 * math.exp(-t / 0.03)) / _musicRate;
    out[(at + i) % out.length] += math.sin(phase) * math.exp(-t / 0.08) * 0.9;
  }
}

void _snare(Float64List out, int at, math.Random r) {
  final len = (0.18 * _musicRate).round();
  for (var i = 0; i < len; i++) {
    final t = i / _musicRate;
    final v = (r.nextDouble() * 2 - 1) * 0.5 + math.sin(2 * math.pi * 190 * t) * 0.35;
    out[(at + i) % out.length] += v * math.exp(-t / 0.05) * 0.6;
  }
}

void _hat(Float64List out, int at, math.Random r, double volume) {
  final len = (0.05 * _musicRate).round();
  var last = 0.0;
  for (var i = 0; i < len; i++) {
    final t = i / _musicRate;
    final n = r.nextDouble() * 2 - 1;
    final high = n - last; // a first difference: the top end only
    last = n;
    out[(at + i) % out.length] += high * math.exp(-t / 0.012) * volume;
  }
}

// ── Building blocks ────────────────────────────────────────────────────────

Float64List _buffer(double seconds) => Float64List((seconds * _rate).round());

Float64List _noise(int length, math.Random r) => Float64List.fromList(List.generate(length, (_) => r.nextDouble() * 2 - 1));

/// A one-pole low-pass at [hz].
Float64List _onePoleLow(Float64List input, double hz, {int rate = _rate}) {
  final k = 1 - math.exp(-2 * math.pi * hz / rate);
  final out = Float64List(input.length);
  var y = 0.0;
  for (var i = 0; i < input.length; i++) {
    y += k * (input[i] - y);
    out[i] = y;
  }
  return out;
}

/// A one-pole low-pass at [hz] over a loop: run round twice, so the filter
/// comes into the start as it left the end.
Float64List _loopLowPass(Float64List input, double hz, {int rate = _rate}) {
  final k = 1 - math.exp(-2 * math.pi * hz / rate);
  final out = Float64List(input.length);
  var y = 0.0;
  for (var pass = 0; pass < 2; pass++) {
    for (var i = 0; i < input.length; i++) {
      y += k * (input[i] - y);
      out[i] = y;
    }
  }
  return out;
}

/// A band-pass at [hz] over a loop, run round twice like [_loopLowPass].
Float64List _loopFilter(Float64List input, double hz, double q) {
  final band = _BandPass();
  final out = Float64List(input.length);
  for (var pass = 0; pass < 2; pass++) {
    for (var i = 0; i < input.length; i++) {
      out[i] = band.next(input[i], hz, q);
    }
  }
  return out;
}

/// A state-variable band-pass (Chamberlin), retunable sample by sample.
class _BandPass {
  double _low = 0, _band = 0;

  double next(double x, double hz, double q, {int rate = _rate}) {
    final f = 2 * math.sin(math.pi * math.min(hz, rate / 6) / rate);
    _low += f * _band;
    final high = x - _low - _band / q;
    _band += f * high;
    return _band;
  }
}

// ── WAV ────────────────────────────────────────────────────────────────────

/// Writes [samples] as assets/audio/[name].wav, scaled so its loudest
/// sample is [peak]. A sound that is not a [loop] fades in and out over a
/// few milliseconds, so it starts and stops without a click.
void _write(String name, Float64List samples, {int rate = _rate, double peak = 0.8, bool loop = false}) {
  if (!loop) {
    final fadeIn = (0.002 * rate).round(), fadeOut = (0.012 * rate).round();
    for (var i = 0; i < fadeIn && i < samples.length; i++) {
      samples[i] *= i / fadeIn;
    }
    for (var i = 0; i < fadeOut && i < samples.length; i++) {
      samples[samples.length - 1 - i] *= i / fadeOut;
    }
  }
  var max = 1e-9;
  for (final v in samples) {
    max = math.max(max, v.abs());
  }
  final scale = peak / max;
  final frames = samples.length;
  final data = ByteData(44 + frames * 2);
  void text(int at, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  data.setUint32(4, 36 + frames * 2, Endian.little);
  text(8, 'WAVE');
  text(12, 'fmt ');
  data
    ..setUint32(16, 16, Endian.little)
    ..setUint16(20, 1, Endian.little) // PCM
    ..setUint16(22, 1, Endian.little) // mono
    ..setUint32(24, rate, Endian.little)
    ..setUint32(28, rate * 2, Endian.little)
    ..setUint16(32, 2, Endian.little)
    ..setUint16(34, 16, Endian.little);
  text(36, 'data');
  data.setUint32(40, frames * 2, Endian.little);
  for (var i = 0; i < frames; i++) {
    data.setInt16(44 + i * 2, (samples[i] * scale * 32767).round().clamp(-32768, 32767), Endian.little);
  }
  final file = File('assets/audio/$name.wav')..writeAsBytesSync(data.buffer.asUint8List());
  stdout.writeln('${file.path}: ${(frames / rate).toStringAsFixed(2)} s, ${file.lengthSync() ~/ 1024} KB');
}
