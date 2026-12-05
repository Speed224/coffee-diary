import 'package:coffee_diary/core/ui/status_chip.dart';
import 'package:coffee_diary/core/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final brightness in Brightness.values) {
    final scheme = AppTheme.of(brightness).colorScheme;
    for (final (name, text) in [
      ('secondary', scheme.secondary),
      ('primary', scheme.primary),
    ]) {
      for (final surface in [scheme.surface, scheme.surfaceContainer]) {
        test('$name chip text is readable (${brightness.name})', () {
          final fill = Color.alphaBlend(
            text.withValues(alpha: StatusChip.fillAlpha),
            surface,
          );
          expect(_contrast(text, fill), greaterThanOrEqualTo(4.5));
        });
      }
    }
  }
}
