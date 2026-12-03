import 'dart:convert';

import 'package:coffee_diary/core/equipment/method_icon.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/features/share/data/share_card_data.dart';
import 'package:coffee_diary/features/share/ui/share_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _tinyPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC';

Future<void> _pump(
  WidgetTester tester,
  ShareCardData data,
  ShareCardOptions options, {
  double textScale = 1,
}) async {
  tester.view.physicalSize = const Size(400, 500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: Align(
        alignment: Alignment.topLeft,
        child: ShareCard(
          data: data,
          options: options,
          photo: data.hasPhoto ? MemoryImage(base64Decode(_tinyPng)) : null,
        ),
      ),
    ),
  );
}

void main() {
  final worst = ShareCardData(
    icon: MethodIcon.mug,
    eyebrow: 'V60 · 30 Nov 2026',
    title: 'N' * 60,
    subtitle: 'R' * 40,
    lines: [for (var i = 0; i < 3; i++) 'Ethiopia, Yirgacheffe ${'x' * 60}'],
    recipe: [for (var i = 0; i < 6; i++) 'Recipe part $i 18 g'],
    score: 10,
    tasteLine: 'Aroma 8 · Body 7 · ${'y' * 60}',
    flavors: [for (var i = 0; i < 6; i++) 'Flavor $i', '+3'],
    notes: 'Sweet and long finish. ' * 30,
    photoPath: 'p',
  );

  testWidgets('worst case: no overflow, fixed size, +3 chip, notes switch', (
    tester,
  ) async {
    await _pump(
      tester,
      worst,
      const ShareCardOptions(brightness: Brightness.dark),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(ShareCard)), shareCardSize);
    expect(find.text('+3'), findsOneWidget);
    expect(find.textContaining('Sweet and long'), findsOneWidget);
    await _pump(
      tester,
      worst,
      const ShareCardOptions(brightness: Brightness.dark, notes: false),
      textScale: 2,
    );
    expect(find.textContaining('Sweet and long'), findsNothing);
  });

  testWidgets('the photo band takes the room the text leaves, down to a '
      'third of the card', (tester) async {
    double band() => tester.getSize(find.byType(Image)).height;
    final cardHeight = shareCardSize.height;
    await _pump(
      tester,
      const ShareCardData(
        icon: MethodIcon.mug,
        eyebrow: 'Tosta',
        title: 'Kenya',
        photoPath: 'p',
      ),
      const ShareCardOptions(brightness: Brightness.light),
    );
    await tester.pumpAndSettle();
    expect(band(), greaterThan(cardHeight / 2));
    await _pump(
      tester,
      worst,
      const ShareCardOptions(brightness: Brightness.light),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The card now fills the box (no margin), so the worst text fits above
    // the minimum: the band shrinks but never below a third.
    expect(band(), greaterThanOrEqualTo(cardHeight / 3 - 0.5));
    expect(band(), lessThan(cardHeight / 2));
  });

  testWidgets('minimal card: title and footer only', (tester) async {
    await _pump(
      tester,
      const ShareCardData(icon: MethodIcon.mug, title: 'Espresso'),
      const ShareCardOptions(brightness: Brightness.light),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Espresso'), findsOneWidget);
    expect(find.text('Coffee Diary'), findsOneWidget);
    expect(find.text('/10'), findsNothing);
  });
}
