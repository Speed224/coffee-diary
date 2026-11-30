import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/backup/backup_providers.dart';

/// Starts the automatic backup for the whole app and tells it when the app
/// leaves and returns to the foreground (ADR-0021).
class BackupHost extends ConsumerStatefulWidget {
  /// Wraps [child], normally the router's navigator.
  const BackupHost({super.key, required this.child});

  /// The app content.
  final Widget child;

  @override
  ConsumerState<BackupHost> createState() => _BackupHostState();
}

class _BackupHostState extends ConsumerState<BackupHost> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Reading the provider starts the service.
    final service = ref.read(backupServiceProvider);
    _lifecycle = AppLifecycleListener(
      onHide: service.appHidden,
      onResume: service.appResumed,
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
