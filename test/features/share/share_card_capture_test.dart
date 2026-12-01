import 'dart:typed_data';

import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/features/share/data/share_card_data.dart';
import 'package:coffee_diary/features/share/ui/share_card.dart';
import 'package:coffee_diary/features/share/ui/share_card_capture.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('captures a 1080 x 1350 PNG', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Align(
          child: RepaintBoundary(
            key: key,
            child: const ShareCard(
              data: ShareCardData(icon: Icons.coffee, title: 'Kenya'),
              options: ShareCardOptions(brightness: Brightness.light),
            ),
          ),
        ),
      ),
    );
    // `endOfFrame` needs a frame (pumped here), `toImage` needs real async.
    final capture = tester.runAsync(() => captureShareCard(key));
    await tester.pump();
    final bytes = (await capture)!;
    expect(bytes.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10]);
    final header = ByteData.sublistView(bytes);
    expect(header.getUint32(16), 1080);
    expect(header.getUint32(20), 1350);
  });
}
