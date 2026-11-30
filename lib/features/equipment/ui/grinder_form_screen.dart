import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/equipment/equipment_providers.dart';
import '../../../core/equipment/grinders_repository.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/name_form_page.dart';

/// Creates a grinder, or edits grinder [grinderId].
class GrinderFormScreen extends ConsumerWidget {
  const GrinderFormScreen({this.grinderId, super.key});

  final String? grinderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final id = grinderId;
    final grinder = id == null ? null : ref.watch(grinderProvider(id)).value;
    if (id != null && grinder == null) return Scaffold(appBar: AppBar());
    return NameFormPage(
      title: grinder == null ? l10n.grinderNew : l10n.grinderEditTitle,
      nameLabel: l10n.fieldName,
      initialName: grinder?.name,
      initialNotes: grinder?.notes,
      withNotes: true,
      onSave: (name, notes) async {
        final repo = ref.read(grindersRepositoryProvider);
        final draft = GrinderDraft(name: name, notes: notes);
        if (id == null) {
          await repo.create(draft);
        } else {
          await repo.update(id, draft);
        }
        if (context.mounted) context.pop();
      },
    );
  }
}
