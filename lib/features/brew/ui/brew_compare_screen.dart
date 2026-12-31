import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../app/routes.dart';
import '../../../core/brew/brew_labels.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/equipment/brew_method_config.dart';
import '../../../core/equipment/method_icon_view.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/rating/rating_providers.dart';
import '../../../core/ui/field_pair.dart';
import '../../../core/ui/status_chip.dart';
import '../../../core/ui/tokens.dart';
import '../../../core/ui/waiting_page.dart';
import '../data/brew_compare.dart';

/// Two brews side by side: the one you started from on the left, the picked
/// one on the right; the rows that differ are tinted (BT12).
class BrewCompareScreen extends ConsumerStatefulWidget {
  const BrewCompareScreen({required this.idA, required this.idB, super.key});

  final String idA;
  final String idB;

  @override
  ConsumerState<BrewCompareScreen> createState() => _BrewCompareScreenState();
}

class _BrewCompareScreenState extends ConsumerState<BrewCompareScreen> {
  bool _onlyDifferences = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    for (final id in [widget.idA, widget.idB]) {
      ref.listen(brewEntryProvider(id), (_, next) {
        if (next.hasValue && next.value == null) leaveMissing(context);
      });
    }
    final entryA = ref.watch(brewEntryProvider(widget.idA));
    final entryB = ref.watch(brewEntryProvider(widget.idB));
    final ratingA = ref.watch(ratingEntryProvider(widget.idA));
    final ratingB = ref.watch(ratingEntryProvider(widget.idB));
    final a = entryA.value;
    final b = entryB.value;
    if (a == null || b == null || !ratingA.hasValue || !ratingB.hasValue) {
      return WaitingPage(of: [entryA, entryB, ratingA, ratingB]);
    }
    final all = compareBrews(
      l10n,
      locale,
      a,
      b,
      ratingA: ratingA.value,
      ratingB: ratingB.value,
    );
    final rows = _onlyDifferences ? all.where((r) => r.differs).toList() : all;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.brewCompareTitle)),
      body: ListView.builder(
        padding: const EdgeInsets.all(Spacing.m),
        itemCount: rows.length + 2,
        itemBuilder: (context, i) => switch (i) {
          0 => _Heads(a: a, b: b),
          1 => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.brewCompareOnlyDifferences),
            value: _onlyDifferences,
            onChanged: (on) => setState(() => _onlyDifferences = on),
          ),
          _ when rows.isEmpty => Text(l10n.brewCompareNoDifferences),
          _ => _CompareRowView(rows[i - 2]),
        },
      ),
    );
  }
}

class _Heads extends StatelessWidget {
  const _Heads({required this.a, required this.b});

  final BrewEntry a;
  final BrewEntry b;

  @override
  Widget build(BuildContext context) =>
      FieldPair(_Head(entry: a), _Head(entry: b));
}

/// A column head: the date, the title and the method icon; opens the brew.
class _Head extends StatelessWidget {
  const _Head({required this.entry});

  final BrewEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    final date = DateFormat.yMMMd(locale)
        .add_Hm()
        .format(entry.brew.brewedAt.toLocal());
    return InkWell(
      borderRadius: BorderRadius.circular(Radii.field),
      onTap: () => context.push(AppRoutes.brew(entry.brew.id)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Sizes.minTouch),
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MethodIconView(entry.method.methodIcon),
              Text(date, style: theme.textTheme.labelMedium),
              Text(brewTitle(l10n, entry), style: theme.textTheme.titleSmall),
            ],
          ),
        ),
      ),
    );
  }
}

/// One compare row: the label above, the two values side by side; tinted and
/// announced as "different" when they differ.
class _CompareRowView extends StatelessWidget {
  const _CompareRowView(this.row);

  final CompareRow row;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const none = '–';
    final a = row.a ?? none;
    final b = row.b ?? none;
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: context.l10n.brewCompareRowSemantics(
        row.label,
        a,
        b,
        row.differs.toString(),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: Spacing.s),
        padding: const EdgeInsets.all(Spacing.s),
        decoration: BoxDecoration(
          color: row.differs
              ? scheme.secondary.withValues(alpha: StatusChip.fillAlpha)
              : null,
          borderRadius: BorderRadius.circular(Radii.field),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              row.label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            FieldPair(Text(a), Text(b)),
          ],
        ),
      ),
    );
  }
}
