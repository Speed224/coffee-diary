import 'dart:math' as math;

import 'package:coffee_diary/core/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  for (final (name, theme) in [
    ('light', AppTheme.light()),
    ('dark', AppTheme.dark()),
  ]) {
    test('origins map colors are readable in $name', () {
      final colors = theme.extension<AppColors>()!;
      final scheme = theme.colorScheme;
      final scale = [
        for (var i = 0; i < 5; i++)
          Color.lerp(colors.mapFew, colors.mapMany, i / 4)!,
      ];
      expect(
        _contrast(scale.first, scheme.surfaceContainerHighest),
        greaterThanOrEqualTo(1.3),
      );
      for (final shade in scale) {
        expect(_contrast(scheme.onSurface, shade), greaterThanOrEqualTo(2));
      }
      // More brews = darker, in both themes.
      for (var i = 0; i < 4; i++) {
        expect(
          scale[i + 1].computeLuminance(),
          lessThan(scale[i].computeLuminance()),
        );
      }
    });
  }
}
