import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../ui/status_chip.dart';
import 'sync_providers.dart';
import 'sync_repository.dart';

/// The source tag of row [id] (ADR-0043, owner Q4: always shown): the
/// source's name (with a "removed" mark when it left the source) or
/// "Yours". Null while [tags] is loading. Callers skip built-ins.
Widget? sourceTagChip(
  BuildContext context,
  Map<String, SourceTag>? tags,
  String id,
) {
  if (tags == null) return null;
  final l10n = context.l10n;
  final tag = tags[id];
  if (tag == null) {
    return StatusChip(
      label: l10n.syncSourceYours,
      tone: StatusTone.neutral,
      dense: true,
    );
  }
  return StatusChip(
    label: tag.sourceName,
    tone: StatusTone.neutral,
    dense: true,
    icon: tag.goneUpstream ? Icons.link_off : null,
    semanticsLabel: tag.goneUpstream ? l10n.syncSourceRemoved : null,
  );
}

/// Watches the tags of [target] and returns the tag builder of a row id
/// ([sourceTagChip]): one line per picker or list.
Widget? Function(String id) watchSourceTags(
  BuildContext context,
  WidgetRef ref,
  String target,
) {
  final tags = ref.watch(sourceTagsProvider(target)).value;
  return (id) => sourceTagChip(context, tags, id);
}
