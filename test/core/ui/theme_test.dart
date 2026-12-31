import 'package:coffee_diary/core/ui/theme.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final entry in {
    'light': AppTheme.light(),
    'dark': AppTheme.dark(),
  }.entries) {
    test('popup menus use the card radius (${entry.key})', () {
      final shape = entry.value.popupMenuTheme.shape! as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(Radii.card));
      expect(
        entry.value.popupMenuTheme.color,
        entry.value.colorScheme.surfaceContainer,
      );
    });

    test('dialogs and sheets darken the page alike (${entry.key})', () {
      expect(entry.value.dialogTheme.barrierColor, Colors.black54);
      expect(entry.value.bottomSheetTheme.modalBarrierColor, Colors.black54);
    });
  }
}
