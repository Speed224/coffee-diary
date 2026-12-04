import 'package:coffee_diary/core/equipment/method_icon.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/stock/label_color.dart';
import 'package:coffee_diary/core/ui/coffee_label_art.dart';
import 'package:coffee_diary/features/share/data/share_card_data.dart';
import 'package:coffee_diary/features/share/ui/share_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, ShareCardData data, bool photo) async {
  tester.view.physicalSize = const Size(400, 500);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Align(
        alignment: Alignment.topLeft,
        child: ShareCard(
          data: data,
          options: ShareCardOptions(brightness: Brightness.light, photo: photo),
        ),
      ),
    ),
  );
}

void main() {
  const data = ShareCardData(
    icon: MethodIcon.mug,
    title: 'Kochere',
    lines: ['Ethiopia'],
    label: CoffeeLabelData(
      name: 'Kochere',
      roaster: 'Tazza',
      color: LabelColor.ochre,
    ),
  );

  testWidgets('a coffee without photo gets the label band, switch hides it', (
    tester,
  ) async {
    expect(data.hasImage, isTrue);
    expect(data.hasPhoto, isFalse);
    await _pump(tester, data, true);
    expect(tester.takeException(), isNull);
    expect(find.byType(CoffeeLabelArt), findsOneWidget);
    expect(tester.getSize(find.byType(ShareCard)), shareCardSize);
    await _pump(tester, data, false);
    expect(find.byType(CoffeeLabelArt), findsNothing);
  });
}
