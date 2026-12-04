import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/coffee_link/coffee_link.dart';
import 'package:coffee_diary/core/export/export_providers.dart';
import 'package:coffee_diary/core/photos/photo_providers.dart';
import 'package:coffee_diary/core/platform/file_transfer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/coffee_label_art.dart';
import 'package:coffee_diary/features/share/ui/share_card.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/coffee_photo_ui.dart';
import '../../helpers/data_ui.dart';
import '../../helpers/fake_file_transfer.dart';
import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/temp_dir.dart';

const _tinyPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC';

class _Rig {
  _Rig(this.files, this.temp, this.brew, this.coffee);
  final FakeFileTransfer files;
  final Directory temp;
  final String brew, coffee;
}

/// The app at phone size with fakes, a rated brew `b` and its coffee `c`.
Future<_Rig> _pump(
  WidgetTester tester, {
  String? brewNotes = 'Sweet and clean',
  bool photo = false,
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
  final container = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold).first),
  );
  final fx = Fixtures(db);
  final coffee = await fx.coffee(name: 'Kenya', roaster: 'Tosta');
  if (photo) {
    final file = container.read(photoStoreProvider).fileOf('photos/c.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(base64Decode(_tinyPng));
    await insertPhotoPath(db, coffee, 'photos/c.png');
  }
  final lot = await fx.lot(coffee);
  final brew = await fx.brew(lot, 18, water: 300);
  await fx.rating(brew, 8, notes: brewNotes);
  await tester.pumpAndSettle();
  return _Rig(files, temp, brew, coffee);
}

/// Opens the preview; with a [photo] the decode runs in real time behind a
/// progress indicator, so only the first frames are pumped.
Future<void> _open(
  WidgetTester tester,
  _Rig rig, {
  bool coffee = false,
  bool photo = false,
}) async {
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first)).push(
      coffee
          ? AppRoutes.coffeeShare(rig.coffee)
          : AppRoutes.brewShare(rig.brew),
    ),
  );
  if (photo) {
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
  } else {
    await tester.pumpAndSettle();
  }
}

/// Opacity of the card's frame (0 while the card is still loading).
double _cardOpacity(WidgetTester tester) => tester
    .widget<Opacity>(
      find.ancestor(of: find.byType(ShareCard), matching: find.byType(Opacity)),
    )
    .opacity;

Finder _button(String tooltip) => find.ancestor(
  of: find.byTooltip(tooltip),
  matching: find.byType(IconButton),
);

/// Opens the Save menu and picks [option].
Future<void> _saveVia(WidgetTester tester, String option) async {
  await tester.tap(find.byTooltip('Save the card'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option));
  await untilIdle(tester);
}

void main() {
  testWidgets('share and save send a PNG from exports/, with no overflow', (
    tester,
  ) async {
    final rig = await _pump(tester);
    await _open(tester, rig);
    expect(find.text('Share card'), findsOneWidget);
    expect(find.byType(ShareCard), findsOneWidget);
    // Icon-only controls; right-handed: Save sits left of the primary Share.
    expect(find.text('Share…'), findsNothing);
    expect(
      tester.getTopLeft(find.byTooltip('Save the card')).dx,
      lessThan(tester.getTopLeft(find.byTooltip('Share…')).dx),
    );
    // The theme toggle is down with the switches, on the hand's edge.
    expect(
      tester.getCenter(find.byTooltip('Dark card')).dy,
      greaterThan(tester.getCenter(find.byType(ShareCard)).dy),
    );
    expect(
      tester.getCenter(find.widgetWithText(SwitchListTile, 'Notes')).dx,
      lessThan(tester.getCenter(find.byTooltip('Dark card')).dx),
    );

    await tester.tap(find.byTooltip('Share…'));
    await untilIdle(tester);
    expect(rig.files.shared, hasLength(1));
    final shared = rig.files.shared.single;
    expect(shared.path, startsWith('${rig.temp.path}/exports/'));
    expect(shared.path, endsWith('.png'));
    expect(shared.readAsBytesSync().sublist(1, 4), 'PNG'.codeUnits);

    await _saveVia(tester, 'Choose location…');
    expect(rig.files.saved.single, endsWith('.png'));
    expect(find.text('File saved'), findsOneWidget);
    expect(rig.files.gallery, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Save > Gallery adds the PNG to the gallery; Android 8-9 falls '
      'back to the picker', (tester) async {
    final rig = await _pump(tester);
    await _open(tester, rig);
    await _saveVia(tester, 'Gallery');
    final saved = rig.files.gallery.single;
    expect(saved.bytes.sublist(1, 4), 'PNG'.codeUnits);
    expect(saved.fileName, endsWith('.png'));
    expect(saved.album, 'Coffee Diary');
    expect(find.text('Saved to Gallery'), findsOneWidget);
    expect(rig.files.saved, isEmpty);

    rig.files.galleryResult = GallerySaveStatus.unsupported;
    // The SnackBar covers the actions.
    ScaffoldMessenger.of(tester.element(find.byType(ShareCard)))
        .removeCurrentSnackBar();
    await tester.pumpAndSettle();
    await _saveVia(tester, 'Gallery');
    expect(rig.files.saved.single, endsWith('.png'));
    expect(rig.files.gallery, hasLength(2));
  });

  testWidgets('a theme switch gates Share until the card settles; a tap in '
      'the same frame shares the settled card', (tester) async {
    final rig = await _pump(tester, photo: true);
    await _open(tester, rig, photo: true);
    await untilTrue(
      tester,
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Dark card'));
    await tester.pump();
    expect(tester.widget<IconButton>(_button('Share…')).onPressed, isNull);
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(_button('Share…')).onPressed, isNotNull);
    expect(tester.widget<IconButton>(_button('Dark card')).isSelected, isTrue);

    await tester.tap(find.byTooltip('Dark card'));
    await tester.tap(find.byTooltip('Share…'));
    await untilIdle(tester);
    expect(find.text('Couldn’t create the image. Try again.'), findsNothing);
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find
          .ancestor(
            of: find.byType(ShareCard),
            matching: find.byType(RepaintBoundary),
          )
          .first,
    );
    final settled = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: shareCardPixelRatio);
      final png = await image.toByteData(format: ImageByteFormat.png);
      image.dispose();
      return png!.buffer.asUint8List();
    });
    expect(rig.files.shared.single.readAsBytesSync(), settled);
  });

  testWidgets('no photo and no notes: only the Image switch (the label)', (
    tester,
  ) async {
    final rig = await _pump(tester, brewNotes: null);
    await _open(tester, rig);
    expect(find.byType(SwitchListTile), findsOneWidget);
    expect(find.widgetWithText(SwitchListTile, 'Image'), findsOneWidget);
    expect(find.byType(CoffeeLabelArt), findsOneWidget);
    expect(find.byTooltip('Dark card'), findsOneWidget);
  });

  testWidgets('photo and notes switches turn the parts off', (tester) async {
    final rig = await _pump(tester, photo: true);
    await _open(tester, rig, photo: true);
    // While the photo decodes (real time), a progress indicator stands in for
    // the card, which then appears whole, with Share enabled.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(_cardOpacity(tester), 0);
    expect(tester.widget<IconButton>(_button('Share…')).onPressed, isNull);
    await untilTrue(
      tester,
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(_cardOpacity(tester), 1);
    expect(find.byType(Image), findsOneWidget);
    expect(tester.widget<IconButton>(_button('Share…')).onPressed, isNotNull);
    expect(find.widgetWithText(SwitchListTile, 'Notes'), findsOneWidget);
    expect(find.widgetWithText(SwitchListTile, 'Image'), findsOneWidget);
    await tester.tap(find.widgetWithText(SwitchListTile, 'Notes'));
    await tester.pumpAndSettle();
    expect(find.text('Sweet and clean'), findsNothing);
    await tester.tap(find.widgetWithText(SwitchListTile, 'Image'));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('the coffee card sends its import link as text while the '
      'switch is on; Save and the brew card never do', (tester) async {
    final rig = await _pump(tester);
    await _open(tester, rig, coffee: true);
    expect(find.widgetWithText(SwitchListTile, 'Import link'), findsOneWidget);

    await tester.tap(find.byTooltip('Share…'));
    await untilIdle(tester);
    final text = rig.files.sharedTexts.single!;
    expect(
      text,
      startsWith('Kenya: add it to your Coffee Diary $coffeeLinkBase'),
    );
    expect(decodeCoffeeLink(text.split(' ').last), isA<CoffeeLinkOk>());

    await tester.tap(find.widgetWithText(SwitchListTile, 'Import link'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Share…'));
    await untilIdle(tester);
    expect(rig.files.sharedTexts.last, isNull);
  });

  testWidgets('the brew card has no link switch', (tester) async {
    final rig = await _pump(tester);
    await _open(tester, rig);
    expect(find.text('Import link'), findsNothing);
    await tester.tap(find.byTooltip('Share…'));
    await untilIdle(tester);
    expect(rig.files.sharedTexts.single, isNull);
  });

  testWidgets('left-handed puts Share on the left', (tester) async {
    final rig = await _pump(
      tester,
      settings: const AppSettings(handedness: Handedness.left),
    );
    await _open(tester, rig, coffee: true);
    expect(
      tester.getTopLeft(find.byTooltip('Share…')).dx,
      lessThan(tester.getTopLeft(find.byTooltip('Save the card')).dx),
    );
    // The theme toggle moves to the left edge too.
    expect(
      tester.getCenter(find.byTooltip('Dark card')).dx,
      lessThan(tester.getCenter(find.byType(ShareCard)).dx),
    );
  });

  testWidgets('a failed delivery shows the error and re-enables the buttons', (
    tester,
  ) async {
    final rig = await _pump(tester);
    await _open(tester, rig);
    rig.files.deliverError = Exception('boom');
    await tester.tap(find.byTooltip('Share…'));
    await untilIdle(tester);
    expect(find.text('Couldn’t create the image. Try again.'), findsOneWidget);
    expect(tester.widget<IconButton>(_button('Share…')).onPressed, isNotNull);
  });

  testWidgets('a missing brew closes the screen with a message', (
    tester,
  ) async {
    final rig = await _pump(tester);
    unawaited(
      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .push(AppRoutes.brewShare('missing')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Share card'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(rig.files.shared, isEmpty);
  });
}
