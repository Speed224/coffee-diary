import 'package:coffee_diary/core/ui/favorite_star.dart';
import 'package:coffee_diary/core/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_kit.dart';

double _ratio(Color a, Color b) {
  final la = a.computeLuminance() + 0.05;
  final lb = b.computeLuminance() + 0.05;
  return la > lb ? la / lb : lb / la;
}

void main() {
  // Two cases cover both themes and both locales (no lang x theme matrix).
  for (final (brightness, lang) in [
    (Brightness.light, 'en'),
    (Brightness.dark, 'it'),
  ]) {
    {
      testWidgets('favorite star (${brightness.name}, $lang)', (tester) async {
        var value = false;
        await pumpKit(
          tester,
          StatefulBuilder(
            builder: (context, set) => Column(
              children: [
                DefaultTextStyle.merge(
                  style: const TextStyle(fontSize: 20),
                  child: const Row(children: [Text('Name'), FavoriteStar()]),
                ),
                FavoriteToggle(
                  value: value,
                  onChanged: (v) => set(() => value = v),
                ),
              ],
            ),
          ),
          locale: Locale(lang),
          brightness: brightness,
          textScale: 2,
        );
        final scheme = AppTheme.of(brightness).colorScheme;

        // Brown (secondary), not amber, readable on every surface it sits on.
        final star = tester.widget<Icon>(find.byIcon(Icons.star_rounded));
        expect(star.color, scheme.secondary);
        expect(_ratio(star.color!, scheme.surface), greaterThanOrEqualTo(3));
        expect(
          _ratio(star.color!, scheme.surfaceContainer),
          greaterThanOrEqualTo(3),
        );
        // As tall as the 20 sp line at text scale 2.
        expect(star.size, 40);
        expect(
          find.bySemanticsLabel(lang == 'en' ? 'Favourite' : 'Preferito'),
          findsOneWidget,
        );

        // The toggle names its next action and flips.
        final off = lang == 'en'
            ? 'Add to favourites'
            : 'Aggiungi ai preferiti';
        final on = lang == 'en'
            ? 'Remove from favourites'
            : 'Togli dai preferiti';
        expect(find.byTooltip(off), findsOneWidget);
        expect(tester.getSize(find.byType(IconButton)).shortestSide, 48);
        await tester.tap(find.byType(IconButton));
        await tester.pump();
        expect(value, isTrue);
        expect(find.byTooltip(on), findsOneWidget);
        final filled = tester.widget<Icon>(find.byIcon(Icons.star));
        expect(filled.color, scheme.secondary);
      });
    }
  }
}
