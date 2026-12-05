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

  testWidgets('icon hugs the label, padding symmetric (compact/normal, '
      'scale, LTR/RTL)', (tester) async {
    for (final compact in [true, false]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        for (final dir in TextDirection.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.of(Brightness.light),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: Directionality(textDirection: dir, child: child!),
              ),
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
          final chip = tester.getRect(find.byType(Chip));
          final icon = tester.getRect(find.byType(Icon));
          final text = tester.getRect(find.text('5 g'));
          final ltr = dir == TextDirection.ltr;
          final gap = ltr ? text.left - icon.right : icon.left - text.right;
          final iconEdge = ltr
              ? icon.left - chip.left
              : chip.right - icon.right;
          final textEdge = ltr
              ? chip.right - text.right
              : text.left - chip.left;
          final why = 'compact=$compact scale=$scale $dir';
          expect(chip.top, lessThanOrEqualTo(text.top), reason: why);
          expect(chip.bottom, greaterThanOrEqualTo(text.bottom), reason: why);
          expect(gap, inInclusiveRange(0, 4), reason: why);
          expect(iconEdge, greaterThanOrEqualTo(5), reason: why);
          expect(iconEdge, closeTo(textEdge, 1), reason: why);
        }
      }
    }
  });
}
