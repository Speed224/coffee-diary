import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/sync/sync_ids.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/name_form_page.dart';
import '../../../core/ui/setting_tile.dart';
import '../../../core/ui/waiting_page.dart';

/// Adds a source, or edits source [sourceId] (ADR-0043). Saving never
/// connects.
class SourceFormScreen extends ConsumerWidget {
  const SourceFormScreen({this.sourceId, super.key});

  final String? sourceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(syncSourcesProvider);
    final list = state.value;
    final id = sourceId;
    final current = list?.where((s) => s.id == id).firstOrNull;
    if (list == null || (id != null && current == null)) {
      return WaitingPage(of: [state]);
    }
    return _SourceForm(
      source: current,
      takenUrls: {
        for (final s in list)
          if (s.id != id) s.baseUrl,
      },
    );
  }
}

class _SourceForm extends ConsumerStatefulWidget {
  const _SourceForm({required this.source, required this.takenUrls});

  final SyncSource? source;
  final Set<String> takenUrls;

  @override
  ConsumerState<_SourceForm> createState() => _SourceFormState();
}

class _SourceFormState extends ConsumerState<_SourceForm> {
  final _controller = FormPageController();
  late final _url = TextEditingController(text: widget.source?.baseUrl);
  late bool _enabled = widget.source?.enabled ?? true;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  String? _urlError(AppLocalizations l10n, String? text) {
    final String url;
    try {
      url = normalizeSourceUrl(text ?? '');
    } on FormatException {
      return l10n.sourceInvalidUrl;
    }
    return widget.takenUrls.contains(url) ? l10n.sourceDuplicate : null;
  }

  Future<void> _save(String name, String? _) async {
    final repo = ref.read(syncRepositoryProvider);
    final source = widget.source;
    if (source == null) {
      await repo.addSource(name: name, url: _url.text);
    } else {
      await repo.updateSource(
        source.id,
        name: name,
        url: _url.text,
        enabled: _enabled,
      );
    }
    if (mounted) context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return NameFormPage(
      title: widget.source == null ? l10n.sourceNewTitle : l10n.sourceEditTitle,
      nameLabel: l10n.sourceName,
      initialName: widget.source?.name,
      controller: _controller,
      onSave: _save,
      children: [
        TextFormField(
          controller: _url,
          keyboardType: TextInputType.url,
          autocorrect: false,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (v) => _urlError(l10n, v),
          onChanged: (_) => _controller.markDirty(),
          decoration: InputDecoration(
            labelText: l10n.sourceAddress,
            hintText: l10n.sourceAddressHint,
          ),
        ),
        if (widget.source != null)
          SettingTile<bool>(
            title: l10n.sourceEnabled,
            value: _enabled,
            onChanged: (on) {
              setState(() => _enabled = on);
              _controller.markDirty();
            },
          ),
      ],
    );
  }
}
