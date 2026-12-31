import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_providers.dart';
import '../../../core/equipment/equipment_providers.dart';
import '../../../core/export/export_names.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/chips_field.dart';
import '../../../core/ui/handed.dart';
import '../../../core/ui/icon_action_button.dart';
import '../../../core/ui/tokens.dart';
import '../../stats/data/stats_providers.dart';
import '../data/year_card_mapper.dart';
import 'card_preview_parts.dart';
import 'image_share_actions.dart';
import 'year_card.dart';

/// Preview of the year in review card with its year chips, Share and Save
/// (BT28-BT30). Starts on [year]; the chips (when more than one year is
/// available) switch the year.
class YearCardScreen extends ConsumerStatefulWidget {
  /// Creates the screen on [year].
  const YearCardScreen({required this.year, super.key});

  /// The calendar year shown first.
  final int year;

  @override
  ConsumerState<YearCardScreen> createState() => _YearCardScreenState();
}

class _YearCardScreenState extends ConsumerState<YearCardScreen>
    with ImageShareActions<YearCardScreen> {
  final _boundary = GlobalKey();
  late int _year = widget.year;
  Brightness? _brightness;

  Brightness get _theme => _brightness ?? Theme.of(context).brightness;

  @override
  GlobalKey get boundaryKey => _boundary;

  @override
  Color get imageBackground => YearCard.backgroundOf(_theme);

  @override
  String imageFileName(DateTime now) => yearCardFileName(_year);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final review = ref.watch(yearReviewProvider(_year));
    final methods = ref.watch(brewMethodsProvider).value ?? const [];
    final origins =
        ref.watch(catalogItemsProvider(CatalogKind.origin)).value ?? const [];
    final years = {
      ...?ref.watch(reviewYearsProvider).value,
      widget.year,
    }.toList()..sort((a, b) => b.compareTo(a));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.yearCardTileTitle('$_year'))),
      body: Column(
        children: [
          if (years.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.m,
                Spacing.s,
                Spacing.m,
                0,
              ),
              child: ChipsField<int>(
                label: l10n.yearCardYear,
                options: years,
                selected: {_year},
                scroll: true,
                labelOf: (y) => '$y',
                onChanged: (s) => setState(() => _year = s.first),
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(Spacing.m),
              child: Center(
                child: review.when(
                  data: (r) => FittedBox(
                    child: CardFrame(
                      boundary: _boundary,
                      child: YearCard(
                        data: yearCardData(
                          l10n,
                          locale,
                          r,
                          methods: methods,
                          origins: origins,
                        ),
                        brightness: _theme,
                      ),
                    ),
                  ),
                  error: (_, _) => Text(l10n.commonLoadError),
                  loading: () => const CircularProgressIndicator(),
                ),
              ),
            ),
          ),
          CardControls(
            brightness: _theme,
            onBrightness: (b) => setState(() => _brightness = b),
            child: const SizedBox.shrink(),
          ),
          HandedActionArea(
            child: HandedActionPair(
              primary: IconActionButton(
                icon: Icons.share_outlined,
                label: l10n.exportShare,
                onPressed: busy || !review.hasValue ? null : shareImage,
              ),
              secondary: IconActionButton(
                tonal: true,
                icon: Icons.save_alt,
                label: l10n.shareCardSaveTitle,
                onPressed: busy || !review.hasValue ? null : saveImage,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
