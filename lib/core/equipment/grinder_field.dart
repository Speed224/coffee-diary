import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../sync/source_tag.dart';
import 'brew_field.dart';
import 'equipment_providers.dart';
import 'grinders_repository.dart';
import 'method_labels.dart';
import 'ordered_item_field.dart';

/// An optional grinder picker with search and create-on-the-spot.
class GrinderField extends ConsumerWidget {
  /// Creates the picker; [onChanged] gets the new id, or null for "Not set".
  const GrinderField({
    required this.selectedId,
    required this.onChanged,
    super.key,
  });

  /// The chosen grinder id.
  final String? selectedId;

  /// Called after the sheet closes with a choice.
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tag = watchSourceTags(context, ref, 'grinders');
    return OrderedItemField<Grinder>(
      label: brewFieldLabel(context.l10n, BrewField.grinder),
      items: ref.watch(grindersProvider).value ?? const [],
      selectedId: selectedId,
      onChanged: onChanged,
      onCreate: (n) =>
          ref.read(grindersRepositoryProvider).create(GrinderDraft(name: n)),
      tagOf: (g) => tag(g.id),
    );
  }
}
