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
  test('filled chip text is readable in both themes', () {
    for (final brightness in Brightness.values) {
      final scheme = AppTheme.of(brightness).colorScheme;
      for (final text in [scheme.secondary, scheme.primary]) {
        for (final surface in [scheme.surface, scheme.surfaceContainer]) {
          final fill = Color.alphaBlend(
            text.withValues(alpha: StatusChip.fillAlpha),
            surface,
          );
          expect(
            _contrast(text, fill),
            greaterThanOrEqualTo(4.5),
            reason: '${brightness.name} $text',
          );
        }
      }
    }
  });

  testWidgets('icon sits close to the label (compact and normal)', (
    tester,
  ) async {
    for (final compact in [true, false]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.of(Brightness.light),
          home: Scaffold(
            body: Center(
              child: StatusChip(
                label: '5 g',
                tone: StatusTone.warning,
                compact: compact,
                icon: Icons.warning_amber_rounded,
              ),
            ),
          ),
        ),
      );
      final icon = tester.getRect(find.byType(Icon));
      final label = tester.getRect(find.text('5 g'));
      expect(label.left - icon.right, inInclusiveRange(0, 6));
    }
  });
}
