// Generates the timer cue sounds (ADR-0034).
//
//   dart run tool/sounds/make_timer_sounds.dart
//
// Writes assets/sounds/timer_edge.wav and timer_mark.wav: RIFF PCM 16-bit mono
// 22,050 Hz sine tones with raised-cosine fades. Deterministic: integer sample
// math only, so the committed bytes can be compared by a test.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

const int sampleRate = 22050;

/// Peak amplitude: -6 dBFS = 32767 / 2.
const int peak = 16383;

/// Fade in and out length in samples (5 ms).
const int fadeSamples = sampleRate * 5 ~/ 1000;

/// One sine tone of [ms] milliseconds at [hz].
List<int> tone(int hz, int ms) {
  final n = sampleRate * ms ~/ 1000;
  return [
    for (var i = 0; i < n; i++)
      () {
        final sine = math.sin(2 * math.pi * hz * i / sampleRate);
        final edge = math.min(i, n - 1 - i);
        final fade = edge >= fadeSamples
            ? 1.0
            : 0.5 * (1 - math.cos(math.pi * edge / fadeSamples));
        return (sine * fade * peak).round();
      }(),
  ];
}

/// [ms] milliseconds of silence.
List<int> silence(int ms) => List.filled(sampleRate * ms ~/ 1000, 0);

/// Start, stop, resume: two quick tones.
List<int> edgeSamples() => [
  ...tone(880, 60),
  ...silence(20),
  ...tone(1320, 60),
];

/// End of bloom or pour: one short tone.
List<int> markSamples() => tone(1320, 50);

/// Encodes [samples] as a RIFF PCM 16-bit mono WAV.
Uint8List wav(List<int> samples) {
  final data = samples.length * 2;
  final out = ByteData(44 + data);
  void tag(int offset, String s) {
    for (var i = 0; i < 4; i++) {
      out.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  out.setUint32(4, 36 + data, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  out.setUint32(16, 16, Endian.little);
  out.setUint16(20, 1, Endian.little); // PCM
  out.setUint16(22, 1, Endian.little); // mono
  out.setUint32(24, sampleRate, Endian.little);
  out.setUint32(28, sampleRate * 2, Endian.little);
  out.setUint16(32, 2, Endian.little);
  out.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  out.setUint32(40, data, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    out.setInt16(44 + i * 2, samples[i], Endian.little);
  }
  return out.buffer.asUint8List();
}

/// The files this tool writes, by path relative to the repository root.
Map<String, Uint8List> outputs() => {
  'assets/sounds/timer_edge.wav': wav(edgeSamples()),
  'assets/sounds/timer_mark.wav': wav(markSamples()),
};

void main() {
  outputs().forEach((path, bytes) {
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes);
    stdout.writeln('wrote $path (${bytes.length} bytes)');
  });
}
