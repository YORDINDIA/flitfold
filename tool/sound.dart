// Rebuild the original PCM effects and looping score with dart tool/sound.dart.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const rate = 24000, tau = 2 * pi;

class Clip {
  Clip(double seconds) : samples = Float64List((rate * seconds).round());
  final Float64List samples;

  void note(
    int midi,
    double at,
    double duration,
    double amp, {
    double slide = 0,
    double attack = .004,
    bool pad = false,
  }) {
    final f = 440 * pow(2, (midi - 69) / 12), start = (at * rate).round();
    final n = (duration * rate).round();
    for (var i = 0; i < n; i++) {
      final t = i / rate, u = i / n;
      final phase = tau * (f * t + slide * t * t / (2 * duration));
      final env = pad
          ? pow(sin(pi * u), 1.7)
          : min(1, t / attack) * exp(-4.3 * u) * min(1, (duration - t) * 30);
      final tone = pad
          ? .45 * sin(phase) +
                .30 * sin(phase * 1.004) +
                .25 * sin(phase * .998)
          : .80 * sin(phase + .33 * exp(-10 * u) * sin(phase * 2.01)) +
                .14 * sin(phase * 2.004) +
                .06 * sin(phase * 3.019) * exp(-6 * u);
      samples[(start + i) % samples.length] += amp * env * tone;
    }
  }

  void wind(double start, double duration, double volume) {
    final random = Random(72);
    var l = 0.0, h = 0.0;
    for (var i = 0; i < duration * rate; i++) {
      final white = random.nextDouble() * 2 - 1;
      l += .25 * (white - l);
      h += .09 * (white - h);
      final u = i / (duration * rate);
      samples[i + (start * rate).floor()] +=
          volume * (l - h) * sin(pi * u) * (1 - u);
    }
  }

  void write(String name) {
    final out = ByteData(44 + samples.length * 2);
    void str(int offset, String text) {
      for (var i = 0; i < text.length; i++) {
        out.setUint8(offset + i, text.codeUnitAt(i));
      }
    }

    void word(int offset, int x) => out.setUint16(offset, x, Endian.little);
    void integer(int offset, int x) => out.setUint32(offset, x, Endian.little);
    str(0, 'RIFF');
    integer(4, out.lengthInBytes - 8);
    str(8, 'WAVEfmt ');
    integer(16, 16);
    word(20, 1);
    word(22, 1);
    integer(24, rate);
    integer(28, rate * 2);
    word(32, 2);
    word(34, 16);
    str(36, 'data');
    integer(40, samples.length * 2);
    for (final (i, x) in samples.indexed) {
      out.setInt16(
        44 + 2 * i,
        (30000 * x / (1 + .48 * x.abs())).round().clamp(-32767, 32767),
        Endian.little,
      );
    }
    File('assets/audio/$name.wav').writeAsBytesSync(out.buffer.asUint8List());
  }
}

void main() {
  Clip(.12)
    ..note(76, 0, .10, .48, slide: -100)
    ..note(64, 0, .08, .22)
    ..write('tap');
  Clip(.42)
    ..wind(0, .28, .55)
    ..note(76, .018, .28, .45, slide: 120)
    ..note(83, .093, .31, .27, slide: 42)
    ..write('escape');
  Clip(.38)
    ..note(51, 0, .19, .62, slide: -91)
    ..note(58, .105, .22, .39, slide: -94)
    ..wind(.015, .11, .8)
    ..write('block');
  Clip(.37)
    ..note(76, 0, .23, .4, slide: -164)
    ..note(69, .069, .28, .47)
    ..write('undo');
  Clip(.50)
    ..note(81, 0, .44, .43)
    ..note(88, .113, .38, .24)
    ..write('hint');
  Clip(.68)
    ..note(74, .0, .42, .52)
    ..note(78, .085, .46, .37)
    ..note(81, .16, .46, .32)
    ..note(86, .225, .44, .24)
    ..write('chain');
  Clip(.82)
    ..note(66, 0, .44, .38)
    ..note(64, .13, .47, .42)
    ..note(59, .27, .54, .49)
    ..write('fail');
  final win = Clip(1.50);
  for (final (i, key) in [62, 69, 74, 78, 81, 86].indexed) {
    win.note(key, i * .094, .90, .38, attack: .009);
    win.note(key - 12, i * .094 + .042, .94, .23, attack: .012);
  }
  win.write('win');

  // Sixteen bars in D. The tails wrap into bar one for a seamless loop.
  final music = Clip(48);
  const harmony = [
    [38, 57, 61, 64, 66],
    [35, 54, 57, 62, 66],
    [31, 50, 57, 59, 62],
    [33, 52, 57, 59, 64],
    [42, 54, 57, 61, 64],
    [35, 54, 59, 62, 66],
    [31, 50, 55, 59, 64],
    [33, 52, 57, 61, 64],
  ];
  const motif = [
    [78, 81, 76],
    [74, 73, 71],
    [69, 71, 74],
    [76, 0, 73],
    [69, 73, 76],
    [78, 0, 74],
    [71, 74, 78],
    [76, 0, 0],
    [74, 78, 81],
    [83, 81, 78],
    [79, 78, 74],
    [76, 73, 69],
    [73, 0, 76],
    [78, 74, 71],
    [69, 0, 71],
    [73, 0, 0],
  ];
  for (var i = 0; i < 16; i++) {
    final chord = harmony[i % 8], at = i * 3.0;
    music.note(chord[0], at, 3.2, .30, attack: .065);
    for (var j = 1; j <= 4; j++) {
      music.note(chord[j], at - .75, 4.55, .095, pad: true);
    }
    for (final (j, index) in [1, 2, 4, 3, 2, 4].indexed) {
      music.note(
        chord[index],
        at + const [0, .375, .75, 1.5, 1.875, 2.625][j],
        1.46,
        j.isEven ? .15 : .087,
        attack: .018,
      );
    }
    for (final (j, midi) in motif[i].indexed) {
      if (midi == 0) continue;
      final t = at + const [.375, 1.125, 1.875][j];
      music.note(midi, t, 1.94, .164, attack: .018);
      music.note(midi, t + .56, 1.33, .034, attack: .028);
    }
  }
  music.write('valley');
}
