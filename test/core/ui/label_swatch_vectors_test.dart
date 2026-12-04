import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/stock/label_color.dart';
import 'package:coffee_diary/core/ui/theme.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0')}';

void main() {
  // The web page draws the same labels from the same file (parity test).
  test('swatches and brand colours equal the shared vectors', () {
    final vectors = jsonDecode(
      File('test/fixtures/coffee_link/vectors.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final swatches = vectors['swatches']! as Map<String, Object?>;
    final labels = swatches['labels']! as Map<String, Object?>;
    expect(labels.keys, LabelColor.values.map((c) => c.name));
    for (final color in LabelColor.values) {
      final s = labelSwatchOf(color);
      expect(labels[color.name], {
        'background': _hex(s.background),
        'ink': _hex(s.ink),
      });
    }
    expect(swatches['brand'], {
      'paper': _hex(BrandColors.paper),
      'ink': _hex(BrandColors.ink),
      'nightInk': _hex(BrandColors.nightInk),
      'nightPaper': _hex(BrandColors.nightPaper),
      'red': _hex(BrandColors.red),
      'nightRed': _hex(BrandColors.nightRed),
    });
  });
}
