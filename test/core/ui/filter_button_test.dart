import 'package:coffee_diary/core/ui/filter_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets(
    'the tune icon is neutral and unlabelled with no filter, tinted with a '
    'count badge with some',
    (t) async {
      var count = 0;
      late StateSetter set;
      await pumpApp(
        t,
        StatefulBuilder(
          builder: (context, setState) {
            set = setState;
            return Scaffold(
              appBar: AppBar(
                actions: [
                  FilterButton(count: count, tooltip: 'Bar', onPressed: () {}),
                ],
              ),
            );
          },
        ),
      );
      final scheme = Theme.of(t.element(find.byType(Scaffold))).colorScheme;
      Color? barBackground() => t
          .widget<IconButton>(find.byType(IconButton))
          .style
          ?.backgroundColor
          ?.resolve({});

      expect(find.byIcon(Icons.tune), findsOneWidget);
      expect(find.byIcon(Icons.filter_list), findsNothing);
      expect(find.byTooltip('Bar'), findsOneWidget);
      expect(find.byType(Text), findsNothing); // no label, no badge
      expect(barBackground(), isNull);

      set(() => count = 2);
      await t.pump();
      expect(find.text('2'), findsOneWidget);
      expect(barBackground(), scheme.primaryContainer);
    },
  );
}
