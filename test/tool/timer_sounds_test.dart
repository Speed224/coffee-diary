import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/sounds/make_timer_sounds.dart' as gen;

void main() {
  final files = gen.outputs();

  test('generator output equals the committed bytes', () {
    for (final e in files.entries) {
      expect(File(e.key).readAsBytesSync(), e.value, reason: e.key);
    }
  });

  group('WAV format', () {
    for (final e in files.entries) {
      test(e.key, () {
        final d = ByteData.sublistView(e.value);
        String tag(int o) => String.fromCharCodes(e.value.sublist(o, o + 4));
        expect(tag(0), 'RIFF');
        expect(tag(8), 'WAVE');
        expect(d.getUint16(20, Endian.little), 1, reason: 'PCM');
        expect(d.getUint16(22, Endian.little), 1, reason: 'mono');
        expect(d.getUint32(24, Endian.little), 22050);
        expect(d.getUint16(34, Endian.little), 16);
        expect(d.getUint32(4, Endian.little), e.value.length - 8);
        expect(d.getUint32(40, Endian.little), e.value.length - 44);
      });
    }
  });

  int samples(String name) => (files[name]!.length - 44) ~/ 2;

  test('durations: edge 140 ms, mark 50 ms', () {
    expect(samples('assets/sounds/timer_edge.wav'), closeTo(3087, 1));
    expect(samples('assets/sounds/timer_mark.wav'), closeTo(1102, 1));
  });

  test('peak is at most -6 dBFS', () {
    for (final bytes in files.values) {
      final d = ByteData.sublistView(bytes);
      var max = 0;
      for (var o = 44; o < bytes.length; o += 2) {
        max = d.getInt16(o, Endian.little).abs() > max
            ? d.getInt16(o, Endian.little).abs()
            : max;
      }
      expect(max, lessThanOrEqualTo(16384));
      expect(max, greaterThan(15000));
    }
  });
}
