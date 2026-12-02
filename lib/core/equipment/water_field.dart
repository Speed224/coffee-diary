import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';
import '../l10n/l10n.dart';
import '../sync/source_tag.dart';
import 'equipment_providers.dart';
import 'ordered_item_field.dart';
import 'water_labels.dart';
import 'waters_repository.dart';

/// An optional "Brew water" picker with search and create-on-the-spot.
class WaterField extends ConsumerWidget {
  /// Creates the picker; [onChanged] gets the new id, or null for "Not set".
  const WaterField({
    required this.selectedId,
    required this.onChanged,
    super.key,
  });

  /// The chosen water id.
  final String? selectedId;

  /// Called after the sheet closes with a choice.
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final tag = watchSourceTags(context, ref, 'waters');
    return OrderedItemField<Water>(
      label: l10n.fieldBrewWater,
      items: ref.watch(watersProvider).value ?? const [],
      selectedId: selectedId,
      onChanged: onChanged,
      onCreate: (n) =>
          ref.read(watersRepositoryProvider).create(WaterDraft(name: n)),
      subtitleOf: (w) => waterPickerSubtitle(l10n, locale, w),
      tagOf: (w) => tag(w.id),
    );
  }
}
