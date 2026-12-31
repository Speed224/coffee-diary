import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show BuildContext, MaterialPage;

import '../core/catalog/catalog_kind.dart';
import '../core/l10n/l10n.dart';
import '../core/platform/photo_capture.dart';
import '../core/sync/sync_button.dart';
import '../core/ui/photo_viewer_page.dart';
import '../features/brew/ui/brew_compare_screen.dart';
import '../features/brew/ui/brew_detail_screen.dart';
import '../features/brew/ui/brew_form_screen.dart';
import '../features/brew/ui/diary_screen.dart';
import '../features/brew/ui/suggestions/suggestions_screen.dart';
import '../features/equipment/ui/grinder_form_screen.dart';
import '../features/equipment/ui/grinders_screen.dart';
import '../features/equipment/ui/maintenance_form_screen.dart';
import '../features/equipment/ui/maintenance_screen.dart';
import '../features/equipment/ui/method_form_screen.dart';
import '../features/equipment/ui/methods_screen.dart';
import '../features/equipment/ui/recipe_form_screen.dart';
import '../features/equipment/ui/recipes_screen.dart';
import '../features/equipment/ui/water_form_screen.dart';
import '../features/equipment/ui/waters_screen.dart';
import '../features/rating/ui/rating_screen.dart';
import '../features/scan/data/scan_models.dart';
import '../features/scan/data/water_scan_models.dart';
import '../features/scan/ui/scan_review_screen.dart';
import '../features/scan/ui/water_review_screen.dart';
import '../features/settings/ui/catalog_value_form_screen.dart';
import '../features/settings/ui/catalog_values_screen.dart';
import '../features/settings/ui/data_screen.dart';
import '../features/settings/ui/privacy_screen.dart';
import '../features/settings/ui/settings_screen.dart';
import '../features/settings/ui/source_form_screen.dart';
import '../features/settings/ui/sources_screen.dart';
import '../features/share/ui/qr_card_screen.dart';
import '../features/share/ui/share_card_screen.dart';
import '../features/share/ui/year_card_screen.dart';
import '../features/stats/ui/origins_map_screen.dart';
import '../features/stats/ui/stats_screen.dart';
import '../features/stock/ui/coffee_detail_screen.dart';
import '../features/stock/ui/coffee_form_screen.dart';
import '../features/stock/ui/coffee_import_screen.dart';
import '../features/stock/ui/lot_form_screen.dart';
import '../features/stock/ui/stock_screen.dart';
import 'app_shell.dart';
import 'routes.dart';

/// Leaves a screen whose row is gone: back when possible, else the diary.
void leaveMissing(BuildContext context) =>
    context.canPop() ? context.pop() : context.go(AppRoutes.diary);

CatalogKind? _kindOf(GoRouterState state) =>
    CatalogKind.values.asNameMap()[state.pathParameters['kind']];

/// Sends an unknown `:kind` back to the settings tab.
String? _knownKind(BuildContext context, GoRouterState state) =>
    _kindOf(state) == null ? AppRoutes.settings : null;

/// The app router: four tabs kept alive in an indexed stack.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.diary,
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.diary,
                builder: (context, state) => const DiaryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.stock,
                builder: (context, state) => const StockScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.stats,
                builder: (context, state) => const StatsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      // Full-screen routes: top level, so they open above the tab shell.
      // `/coffees/new` must stay before `/coffees/:coffeeId`.
      GoRoute(
        path: AppRoutes.privacy,
        builder: (context, state) => const PrivacyScreen(),
      ),
      GoRoute(
        path: AppRoutes.statsOrigins,
        builder: (context, state) => const OriginsMapScreen(),
      ),
      GoRoute(
        path: '/stats/year/:year',
        // Not a year (restored state, deep link): back to Stats.
        redirect: (context, state) =>
            int.tryParse(state.pathParameters['year'] ?? '') == null
            ? AppRoutes.stats
            : null,
        builder: (context, state) =>
            YearCardScreen(year: int.parse(state.pathParameters['year']!)),
      ),
      GoRoute(
        path: AppRoutes.coffeeNew,
        builder: (context, state) =>
            CoffeeFormScreen(startWith: state.extra as PhotoSource?),
      ),
      GoRoute(
        path: AppRoutes.coffeeImport,
        // Opened without its link (restored state): go back to the diary.
        redirect: (context, state) =>
            state.extra is String ? null : AppRoutes.diary,
        builder: (context, state) =>
            CoffeeImportScreen(link: state.extra as String),
      ),
      GoRoute(
        path: AppRoutes.scan,
        // Opened without its request (restored state, deep link): go back.
        redirect: (context, state) =>
            state.extra is ScanRequest ? null : AppRoutes.diary,
        pageBuilder: (context, state) => MaterialPage<ScanOutcome>(
          fullscreenDialog: true,
          key: state.pageKey,
          child: ScanReviewScreen(request: state.extra as ScanRequest),
        ),
      ),
      GoRoute(
        path: AppRoutes.scanWater,
        redirect: (context, state) =>
            state.extra is WaterScanRequest ? null : AppRoutes.diary,
        pageBuilder: (context, state) => MaterialPage<WaterPrefill>(
          fullscreenDialog: true,
          key: state.pageKey,
          child: WaterReviewScreen(request: state.extra as WaterScanRequest),
        ),
      ),
      GoRoute(
        path: AppRoutes.photo,
        redirect: (context, state) =>
            state.extra is String ? null : AppRoutes.diary,
        builder: (context, state) => PhotoViewerPage(
          file: File(state.extra as String),
          semanticLabel: context.l10n.photoSemantic,
        ),
      ),
      GoRoute(
        path: '/coffees/:coffeeId',
        builder: (context, state) =>
            CoffeeDetailScreen(coffeeId: state.pathParameters['coffeeId']!),
      ),
      GoRoute(
        path: '/coffees/:coffeeId/edit',
        builder: (context, state) =>
            CoffeeFormScreen(coffeeId: state.pathParameters['coffeeId']),
      ),
      GoRoute(
        path: '/coffees/:coffeeId/share',
        builder: (context, state) => ShareCardScreen(
          target: ShareCoffee(state.pathParameters['coffeeId']!),
        ),
      ),
      GoRoute(
        path: '/coffees/:coffeeId/qr',
        builder: (context, state) =>
            QrCardScreen(coffeeId: state.pathParameters['coffeeId']!),
      ),
      GoRoute(
        path: '/coffees/:coffeeId/lots/new',
        builder: (context, state) => LotFormScreen(
          coffeeId: state.pathParameters['coffeeId'],
          fromScan: state.extra is ScanAddBag
              ? state.extra! as ScanAddBag
              : null,
        ),
      ),
      GoRoute(
        path: '/lots/:lotId/edit',
        builder: (context, state) =>
            LotFormScreen(lotId: state.pathParameters['lotId']),
      ),
      // Brew screens. `new` stays before `:brewId`.
      GoRoute(
        path: AppRoutes.brewNew,
        builder: (context, state) => BrewFormScreen(
          fromBrewId: state.uri.queryParameters['from'],
          suggest: state.uri.queryParameters['suggest'] == '1',
        ),
      ),
      GoRoute(
        path: '/suggestions',
        builder: (context, state) => SuggestionsScreen(
          coffeeIds: {
            for (final id in (state.uri.queryParameters['coffees'] ?? '').split(
              ',',
            ))
              if (id.isNotEmpty) id,
          },
          methodId: state.uri.queryParameters['method'],
        ),
      ),
      GoRoute(
        path: '/brews/:brewId',
        builder: (context, state) =>
            BrewDetailScreen(brewId: state.pathParameters['brewId']!),
      ),
      GoRoute(
        path: '/brews/:brewId/edit',
        builder: (context, state) =>
            BrewFormScreen(brewId: state.pathParameters['brewId']),
      ),
      GoRoute(
        path: '/brews/:brewId/compare/:otherId',
        builder: (context, state) => BrewCompareScreen(
          idA: state.pathParameters['brewId']!,
          idB: state.pathParameters['otherId']!,
        ),
      ),
      GoRoute(
        path: '/brews/:brewId/share',
        builder: (context, state) =>
            ShareCardScreen(target: ShareBrew(state.pathParameters['brewId']!)),
      ),
      GoRoute(
        path: '/brews/:brewId/rate',
        builder: (context, state) =>
            RatingScreen(brewId: state.pathParameters['brewId']!),
      ),
      GoRoute(
        path: AppRoutes.data,
        builder: (context, state) => const DataScreen(),
      ),
      GoRoute(
        path: AppRoutes.sources,
        builder: (context, state) => const SourcesScreen(),
      ),
      GoRoute(
        path: AppRoutes.sourceNew,
        builder: (context, state) => const SourceFormScreen(),
      ),
      GoRoute(
        path: '$syncSourcesPath/:sourceId/edit',
        builder: (context, state) =>
            SourceFormScreen(sourceId: state.pathParameters['sourceId']),
      ),
      // Equipment and catalog screens. `new` stays before the `:id` routes.
      GoRoute(
        path: AppRoutes.methods,
        builder: (context, state) => const MethodsScreen(),
      ),
      GoRoute(
        path: AppRoutes.methodNew,
        builder: (context, state) => const MethodFormScreen(),
      ),
      GoRoute(
        path: '/equipment/methods/:methodId/edit',
        builder: (context, state) =>
            MethodFormScreen(methodId: state.pathParameters['methodId']),
      ),
      GoRoute(
        path: AppRoutes.grinders,
        builder: (context, state) => const GrindersScreen(),
      ),
      GoRoute(
        path: AppRoutes.grinderNew,
        builder: (context, state) => const GrinderFormScreen(),
      ),
      GoRoute(
        path: '/equipment/grinders/:grinderId/edit',
        builder: (context, state) =>
            GrinderFormScreen(grinderId: state.pathParameters['grinderId']),
      ),
      GoRoute(
        path: AppRoutes.waters,
        builder: (context, state) => const WatersScreen(),
      ),
      GoRoute(
        path: AppRoutes.waterNew,
        builder: (context, state) => const WaterFormScreen(),
      ),
      GoRoute(
        path: '/equipment/waters/:waterId/edit',
        builder: (context, state) => WaterFormScreen(
          waterId: state.pathParameters['waterId'],
          prefill: state.extra is WaterPrefill
              ? state.extra! as WaterPrefill
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.maintenance,
        builder: (context, state) => const MaintenanceScreen(),
      ),
      GoRoute(
        path: AppRoutes.maintenanceNew,
        builder: (context, state) => const MaintenanceFormScreen(),
      ),
      GoRoute(
        path: '/equipment/maintenance/:itemId/edit',
        builder: (context, state) =>
            MaintenanceFormScreen(itemId: state.pathParameters['itemId']),
      ),
      GoRoute(
        path: AppRoutes.recipes,
        builder: (context, state) => const RecipesScreen(),
      ),
      GoRoute(
        path: '/equipment/recipes/new',
        builder: (context, state) =>
            RecipeFormScreen(methodId: state.uri.queryParameters['methodId']),
      ),
      GoRoute(
        path: '/equipment/recipes/:recipeId/edit',
        builder: (context, state) =>
            RecipeFormScreen(recipeId: state.pathParameters['recipeId']),
      ),
      GoRoute(
        path: '/catalog/:kind',
        redirect: _knownKind,
        builder: (context, state) => CatalogValuesScreen(_kindOf(state)!),
      ),
      GoRoute(
        path: '/catalog/:kind/new',
        redirect: _knownKind,
        builder: (context, state) => CatalogValueFormScreen(_kindOf(state)!),
      ),
      GoRoute(
        path: '/catalog/:kind/:itemId/edit',
        redirect: _knownKind,
        builder: (context, state) => CatalogValueFormScreen(
          _kindOf(state)!,
          itemId: state.pathParameters['itemId'],
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
