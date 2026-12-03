import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:coffee_diary/core/equipment/method_icon.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/features/share/data/share_card_data.dart';
import 'package:coffee_diary/features/share/ui/share_card.dart';
import 'package:coffee_diary/features/share/ui/share_card_capture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('captures a transparent-cornered 1080 x 1350 PNG '
        '(${brightness.name})', (tester) async {
      final key = GlobalKey();
      final options = ShareCardOptions(brightness: brightness);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Align(
            child: RepaintBoundary(
              key: key,
              child: ShareCard(
                data: const ShareCardData(icon: MethodIcon.mug, title: 'Kenya'),
                options: options,
              ),
            ),
          ),
        ),
      );
      // `endOfFrame` needs pumped frames, `toImage` needs real async time.
      Uint8List? bytes;
      unawaited(
        captureShareCard(
          key,
          background: ShareCard.backgroundOf(options),
        ).then((b) => bytes = b),
      );
      for (var i = 0; i < 200 && bytes == null; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(bytes, isNotNull);
      expect(bytes!.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10]);
      final header = ByteData.sublistView(bytes!);
      expect(header.getUint32(16), 1080);
      expect(header.getUint32(20), 1350);

      final pixels = (await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(bytes!);
        final image = (await codec.getNextFrame()).image;
        final data = await image.toByteData();
        image.dispose();
        codec.dispose();
        return data;
      }))!;
      int alphaAt(int x, int y) => pixels.getUint8((y * 1080 + x) * 4 + 3);
      expect(alphaAt(0, 0), 0, reason: 'corner is transparent');
      expect(alphaAt(1079, 1349), 0, reason: 'opposite corner too');
      expect(alphaAt(540, 675), 255, reason: 'card centre is opaque');
      expect(alphaAt(540, 0), 255, reason: 'card edge is not cropped');
    });
  }

  group('shareCardLooksBroken', () {
    const paper = Color(0xFF16120F);
    const ink = Color(0xFFEFE6DC);
    // 30 x 30 px of [fill], with [inked] px of ink in the first rows.
    ByteData image(Color fill, int inked) {
      final data = ByteData(30 * 30 * 4);
      for (var i = 0; i < 30 * 30; i++) {
        final c = i < inked ? ink : fill;
        data.setUint32(
          i * 4,
          (c.r * 255).round() << 24 |
              (c.g * 255).round() << 16 |
              (c.b * 255).round() << 8 |
              (c.a * 255).round(),
        );
      }
      return data;
    }

    test('a card with content on its background is fine', () {
      expect(shareCardLooksBroken(image(paper, 300), 30, paper), isFalse);
      // A large photo may outnumber the card background.
      expect(shareCardLooksBroken(image(paper, 700), 30, paper), isFalse);
    });

    test('all black, transparent or bare background is broken', () {
      expect(
        shareCardLooksBroken(image(const Color(0xFF000000), 30), 30, paper),
        isTrue,
      );
      expect(
        shareCardLooksBroken(image(const Color(0x00000000), 30), 30, paper),
        isTrue,
      );
      expect(shareCardLooksBroken(image(paper, 0), 30, paper), isTrue);
    });
  });
}
