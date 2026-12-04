import 'dart:math' as math;

import 'package:coffee_diary/core/stock/label_color.dart';
import 'package:coffee_diary/core/ui/coffee_label_art.dart';
import 'package:coffee_diary/core/ui/photo_field.dart';
import 'package:coffee_diary/core/ui/photo_thumb.dart';
import 'package:coffee_diary/core/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_kit.dart';

double _lum(Color c) {
  double f(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

double _contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

const _data = CoffeeLabelData(
  name: 'Yirgacheffe Kochere Natural Reserve Lot',
  roaster: 'Tazza d’Oro',
  origin: '🇪🇹 Ethiopia',
  color: LabelColor.sage,
);

Future<void> _pumpSized(WidgetTester tester, Size size, [Widget? child]) =>
    pumpKit(
      tester,
      Center(
        child: SizedBox.fromSize(
          size: size,
          child: child ?? const CoffeeLabelArt(data: _data),
        ),
      ),
    );

void main() {
  test('label text has at least 4.5:1 on every swatch (light and dark)', () {
    // The swatches do not follow the app theme, so one table covers both.
    final rows = <String>[];
    for (final c in LabelColor.values) {
      final s = labelSwatchOf(c);
      final ratio = _contrast(s.background, s.ink);
      rows.add('${c.name}: ${ratio.toStringAsFixed(2)}');
      expect(ratio, greaterThanOrEqualTo(4.5), reason: c.name);
    }
    expect(rows, hasLength(8));
  });

  test('initials are the first letters of the first two words', () {
    expect(CoffeeLabelArt.initialsOf('  yirga  cheffe natural'), 'YC');
    expect(CoffeeLabelArt.initialsOf('Bourbon'), 'B');
    expect(CoffeeLabelArt.initialsOf('  '), '');
  });

  testWidgets('every layout fits without overflow, long name too', (
    tester,
  ) async {
    for (final size in const [
      Size(56, 56),
      Size(328, 150),
      Size(328, 220),
      Size(160, 100),
    ]) {
      await _pumpSized(tester, size);
      expect(tester.takeException(), isNull, reason: '$size');
      expect(find.byType(CoffeeLabelArt), findsOneWidget);
    }
    await _pumpSized(tester, const Size(56, 56));
    expect(find.text('YK'), findsOneWidget);
    await _pumpSized(tester, const Size(328, 220));
    expect(find.text('Tazza d’Oro'), findsOneWidget);
  });

  testWidgets('PhotoThumb and PhotoField show the fallback without a photo', (
    tester,
  ) async {
    await pumpKit(
      tester,
      const Column(
        children: [
          PhotoThumb(file: null, fallback: Text('thumb-fb')),
          PhotoThumb(file: null),
        ],
      ),
    );
    expect(find.text('thumb-fb'), findsOneWidget);
    expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);

    await pumpKit(
      tester,
      PhotoField(
        file: null,
        addLabel: 'Add',
        semanticLabel: 'Photo',
        onTap: null,
        fallback: const Text('field-fb'),
      ),
    );
    expect(find.text('field-fb'), findsOneWidget);
    expect(find.text('Add'), findsNothing);
  });
}
