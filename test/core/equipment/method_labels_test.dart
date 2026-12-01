import 'package:coffee_diary/core/equipment/brew_field.dart';
import 'package:coffee_diary/core/equipment/built_in_method.dart';
import 'package:coffee_diary/core/equipment/method_labels.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final locales = {
    'en': lookupAppLocalizations(const Locale('en')),
    'it': lookupAppLocalizations(const Locale('it')),
  };

  for (final entry in locales.entries) {
    group('labels in ${entry.key}', () {
      final l10n = entry.value;

      test('every built-in method key has a name', () {
        for (final m in BuiltInMethod.values) {
          expect(l10n.brewMethodName(m.name), isNotEmpty, reason: m.name);
        }
      });

      test('every BrewField has a label', () {
        for (final f in BrewField.values) {
          expect(brewFieldLabel(l10n, f), isNotEmpty, reason: f.name);
        }
      });
    });
  }
}
