import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/brew/brew_labels.dart';
import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/catalog/catalog_field.dart';
import '../../../core/catalog/catalog_kind.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/rating/rating.dart';
import '../../../core/rating/rating_providers.dart';
import '../../../core/rating/ratings_repository.dart';
import '../../../core/ui/form_page.dart';
import '../../../core/ui/score_bar.dart';
import '../../../core/ui/tokens.dart';

/// Rates brew [brewId], or edits its rating (spec m5 §4.2).
///
/// This wrapper waits for the brew and its rating; the form reads them once.
class RatingScreen extends ConsumerWidget {
  /// Creates the screen for brew [brewId].
  const RatingScreen({required this.brewId, super.key});

  /// The brew being rated.
  final String brewId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(brewEntryProvider(brewId), (_, next) {
      if (next.hasValue && next.value == null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(context.l10n.brewMissing)));
        leaveMissing(context);
      }
    });
    final brew = ref.watch(brewEntryProvider(brewId)).value;
    final rating = ref.watch(ratingEntryProvider(brewId));
    if (brew == null || !rating.hasValue) return Scaffold(appBar: AppBar());
    return _RatingForm(brew: brew, rating: rating.value);
  }
}

class _RatingForm extends ConsumerStatefulWidget {
  const _RatingForm({required this.brew, required this.rating});

  final BrewEntry brew;

  /// The stored rating, or null for a new one.
  final RatingEntry? rating;

  @override
  ConsumerState<_RatingForm> createState() => _RatingFormState();
}

class _RatingFormState extends ConsumerState<_RatingForm> {
  final _page = FormPageController();
  late final _notes = TextEditingController(text: widget.rating?.rating.notes);
  late int? _overall = widget.rating?.rating.overall;
  late final Map<RatingAttribute, int> _scores = {...?widget.rating?.scores};
  late List<String> _flavorIds = [...?widget.rating?.flavors.map((f) => f.id)];

  @override
  void initState() {
    super.initState();
    // Opening the screen settles the reminder for this brew (R14).
    ref.read(ratingRemindersProvider).markHandled(widget.brew.brew.id);
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  void _setScore(RatingAttribute a, int? value) {
    setState(() {
      if (value == null) {
        _scores.remove(a);
      } else {
        _scores[a] = value;
      }
    });
    _page.markDirty();
  }

  Future<void> _save() async {
    await ref
        .read(ratingsRepositoryProvider)
        .save(
          widget.brew.brew.id,
          RatingDraft(
            overall: _overall!,
            scores: _scores,
            flavorIds: _flavorIds,
            notes: _notes.text,
          ),
        );
    if (mounted) leaveMissing(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    final brew = widget.brew;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return FormPage(
      title: widget.rating == null ? l10n.ratingTitle : l10n.ratingEditTitle,
      guardDiscard: true,
      controller: _page,
      onSave: _save,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(brewTitle(l10n, brew), style: theme.textTheme.titleMedium),
            Text(brewSubtitle(l10n, locale, brew), style: muted),
            Text(
              DateFormat.yMMMEd(locale)
                  .add_Hm()
                  .format(brew.brew.brewedAt.toLocal()),
              style: muted,
            ),
          ],
        ),
        ScoreField(
          label: l10n.ratingOverall,
          value: _overall,
          large: true,
          validator: (v) => v == null ? l10n.ratingOverallRequired : null,
          onChanged: (v) {
            setState(() => _overall = v);
            _page.markDirty();
          },
        ),
        CatalogField(
          kind: CatalogKind.flavor,
          selectedIds: _flavorIds,
          onChanged: (ids) {
            setState(() => _flavorIds = ids);
            _page.markDirty();
          },
        ),
        ExpansionTile(
          title: Text(l10n.ratingDetails),
          initiallyExpanded: _scores.isNotEmpty,
          maintainState: true,
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final a in RatingAttribute.values)
              Padding(
                padding: const EdgeInsets.only(bottom: Spacing.m),
                child: ScoreField(
                  label: l10n.ratingAttribute(a.name),
                  value: _scores[a],
                  clearable: true,
                  onChanged: (v) => _setScore(a, v),
                ),
              ),
          ],
        ),
        TextFormField(
          controller: _notes,
          textCapitalization: TextCapitalization.sentences,
          minLines: 1,
          maxLines: 4,
          decoration: InputDecoration(labelText: l10n.fieldNotes),
        ),
      ],
    );
  }
}
