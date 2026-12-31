import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'empty_state.dart';

/// Whether this value could not be read and there is no earlier one to show.
extension AsyncLoadFailed on AsyncValue<Object?> {
  /// True for an error without data; false while loading.
  bool get loadFailed => hasError && !hasValue;
}

/// The message shown where a list or a record could not be read.
class LoadError extends StatelessWidget {
  /// Creates the message.
  const LoadError({super.key});

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: Icons.error_outline,
    title: context.l10n.commonLoadError,
  );
}

/// What a screen shows until the values it needs are read: an empty page,
/// or [LoadError] when one of them failed.
class WaitingPage extends StatelessWidget {
  /// Creates the page.
  const WaitingPage({required this.of, super.key});

  /// Every value the screen waits for.
  final List<AsyncValue<Object?>> of;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: of.any((v) => v.loadFailed) ? const LoadError() : null,
  );
}
