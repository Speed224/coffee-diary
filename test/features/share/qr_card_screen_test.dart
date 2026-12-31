import 'dart:io';
import 'dart:typed_data';

import 'package:coffee_diary/app/app.dart';
import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/app/routes.dart';
import 'package:coffee_diary/core/coffee_link/coffee_link.dart';
import 'package:coffee_diary/core/export/export_providers.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/handed.dart';
import 'package:coffee_diary/features/share/ui/qr_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/data_ui.dart';
import '../../helpers/fake_file_transfer.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/temp_dir.dart';

/// Opens the QR screen of a new coffee called [name] on the Stock tab.
Future<(FakeFileTransfer, Directory)> _open(
  WidgetTester tester,
  String name, {
  AppSettings settings = const AppSettings(),
}) async {
  usePhoneView(tester);
  final files = FakeFileTransfer();
  final temp = createTestDir();
  final db = await pumpCoffeeDiary(
    tester,
    settings: settings,
    overrides: [
      fileTransferProvider.overrideWithValue(files),
      tempDirProvider.overrideWithValue(() async => temp),
    ],
  );
  final id = await Fixtures(db).coffee(name: name, roaster: 'Tosta');
  ProviderScope.containerOf(tester.element(find.byType(CoffeeDiaryApp)))
      .read(routerProvider)
      .push(AppRoutes.coffeeQr(id))
      .ignore();
  await tester.pumpAndSettle();
  return (files, temp);
}

/// `(width, height, pixels per metre of the pHYs chunk)` of [png].
(int, int, int?) _pngInfo(Uint8List png) {
  final data = ByteData.sublistView(png);
  int? density;
  for (var i = 8; i < png.length - 12;) {
    final length = data.getUint32(i);
    final type = String.fromCharCodes(png.sublist(i + 4, i + 8));
    if (type == 'pHYs') density = data.getUint32(i + 8);
    i += 12 + length;
  }
  return (data.getUint32(16), data.getUint32(20), density);
}

void main() {
  testWidgets('Share sends the 1181 px, 600 dpi label with the link as text', (
    tester,
  ) async {
    final (files, temp) = await _open(tester, 'Kenya');
    expect(find.byType(QrCard), findsOneWidget);
    expect(
      find.text('Saved as a 5 × 5 cm label for printing.'),
      findsOneWidget,
    );
    expect(
      find.text('Some details were left out to fit the code.'),
      findsNothing,
    );

    await tester.tap(find.byTooltip('Share…'));
    await untilIdle(tester);
    final file = files.shared.single;
    expect(file.path, startsWith('${temp.path}/exports/coffee-diary-qr-'));
    expect(file.path, endsWith('.png'));
    expect(_pngInfo(file.readAsBytesSync()), (1181, 1181, 23622));
    final text = files.sharedTexts.single!;
    expect(
      text,
      startsWith('Kenya: add it to your Coffee Diary $coffeeLinkBase'),
    );
    expect(decodeCoffeeLink(text.split(' ').last), isA<CoffeeLinkOk>());
    expect(tester.takeException(), isNull);
  });

  testWidgets('Save to Gallery keeps the print density and sends no text', (
    tester,
  ) async {
    final (files, _) = await _open(tester, 'Kenya');
    await tester.tap(find.byTooltip('Save the card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gallery'));
    await untilIdle(tester);
    final saved = files.gallery.single;
    expect(saved.fileName, startsWith('coffee-diary-qr-'));
    expect(_pngInfo(saved.bytes), (1181, 1181, 23622));
    expect(files.sharedTexts, isEmpty);
    expect(find.text('Saved to Gallery'), findsOneWidget);
    expect(files.gallery.single.album, 'Coffee Diary');
  });

  testWidgets('a long coffee says that details were left out', (tester) async {
    await _open(tester, 'N' * 120);
    expect(
      find.text('Some details were left out to fit the code.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final hand in Handedness.values) {
    testWidgets('Share sits at the ${hand.name} side', (tester) async {
      await _open(tester, 'Kenya', settings: AppSettings(handedness: hand));
      final x = tester.getCenter(find.byTooltip('Share\u2026')).dx;
      expect(hand.leftSide ? x < 180 : x > 180, isTrue);
    });
  }
}
