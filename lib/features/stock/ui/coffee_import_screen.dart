import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/coffee_link/coffee_link.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/floating_action_scaffold.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/help_hint.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/safe_bottom.dart';
import '../../../core/ui/snack.dart';
import '../../../core/ui/tokens.dart';
import '../data/coffee_link_import.dart';
import '../data/coffees_providers.dart';
import 'widgets/coffee_header.dart';

/// The plan of importing [link]; the link was checked by the screen.
final _planProvider = FutureProvider.autoDispose
    .family<CoffeeImportPlan, String>((ref, link) {
      final result = decodeCoffeeLink(link);
      if (result is! CoffeeLinkOk) throw StateError('not a coffee link');
      return ref
          .watch(coffeeLinkImporterProvider)
          .plan(result.coffee, partial: result.partial);
    });

/// Read-only preview of a coffee link with one floating `+` that imports it
/// (IM4-IM7). Nothing is written before the tap.
class CoffeeImportScreen extends ConsumerStatefulWidget {
  /// Previews [link].
  const CoffeeImportScreen({required this.link, super.key});

  /// The coffee link, as received.
  final String link;

  @override
  ConsumerState<CoffeeImportScreen> createState() => _CoffeeImportScreenState();
}

class _CoffeeImportScreenState extends ConsumerState<CoffeeImportScreen> {
  late final CoffeeLinkResult _result = decodeCoffeeLink(widget.link);
  bool _busy = false;

  Future<void> _import(CoffeeLink coffee) async {
    final l10n = context.l10n;
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final id = await ref.read(coffeeLinkImporterProvider).apply(coffee);
      unawaited(router.pushReplacement(AppRoutes.coffee(id)));
      snackOn(messenger, l10n.coffeeImportDone);
    } on Exception {
      snackOn(messenger, l10n.commonLoadError);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final result = _result;
    final title = Text(l10n.coffeeImportTitle);
    if (result is! CoffeeLinkOk) {
      return Scaffold(
        appBar: AppBar(title: title),
        body: EmptyState(
          icon: Icons.link_off,
          title: result is CoffeeLinkTooNew
              ? l10n.coffeeImportTooNew
              : l10n.coffeeImportInvalid,
        ),
      );
    }
    final plan = ref.watch(_planProvider(widget.link));
    final theme = Theme.of(context);
    final hint = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return FloatingActionScaffold(
      appBar: AppBar(
        title: title,
        actions: [
          HelpButton(
            tooltip: l10n.helpMoreInfo,
            onPressed: () => showSafeSheet<void>(
              context: context,
              showDragHandle: true,
              builder: (_) => HelpSheet(
                title: l10n.coffeeImportTitle,
                children: [Text(l10n.coffeeImportHelp)],
              ),
            ),
          ),
        ],
      ),
      body: plan.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) =>
            EmptyState(icon: Icons.error_outline, title: l10n.commonLoadError),
        data: (plan) {
          final existing = plan.existingCoffeeId;
          return ListView(
            padding: EdgeInsets.only(
              bottom: FloatingActionScaffold.clearance(context),
            ),
            children: [
              CoffeeHeader(view: plan.preview),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Spacing.m),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: Spacing.s,
                  children: [
                    if (plan.partial)
                      Text(l10n.coffeeImportPartial, style: hint),
                    if (plan.newValues.isNotEmpty)
                      Text(
                        l10n.coffeeImportNewValues(plan.newValues.join(', ')),
                        style: hint,
                      ),
                    if (existing != null) ...[
                      Text(l10n.coffeeImportExists(plan.coffee.name)),
                      HandedAlign(
                        child: TextButton(
                          onPressed: () => context.pushReplacement(
                            AppRoutes.coffee(existing),
                          ),
                          child: Text(l10n.coffeeImportOpen),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
      action: plan.hasValue
          ? IconFab(
              icon: addIcon,
              label: l10n.coffeeImportAction,
              onPressed: _busy ? null : () => _import(plan.requireValue.coffee),
            )
          : null,
    );
  }
}
