import 'package:coffee_diary/core/ui/filter_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  testWidgets('grey and unlabelled with no filter, primary container and a '
      'count badge with some; the app bar icon is tinted only when on', (
    t,
  ) async {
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
            floatingActionButton: FilterButton(
              floating: true,
              count: count,
              tooltip: 'Float',
              onPressed: () {},
            ),
          );
        },
      ),
    );
    final scheme = Theme.of(t.element(find.byType(Scaffold))).colorScheme;
    FloatingActionButton fab() => t.widget(find.byType(FloatingActionButton));
    Color? barBackground() => t
        .widget<IconButton>(find.byType(IconButton))
        .style
        ?.backgroundColor
        ?.resolve({});

    expect(fab().backgroundColor, scheme.surfaceContainerHighest);
    expect(fab().foregroundColor, scheme.onSurfaceVariant);
    expect(find.byTooltip('Float'), findsOneWidget);
    expect(find.byType(Text), findsNothing); // no label, no badge
    expect(barBackground(), isNull);

    set(() => count = 2);
    await t.pump();
    expect(fab().backgroundColor, scheme.primaryContainer);
    expect(fab().foregroundColor, scheme.onPrimaryContainer);
    expect(find.text('2'), findsNWidgets(2)); // both badges
    expect(barBackground(), scheme.primaryContainer);
  });
}
