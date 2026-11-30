import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/brew/ui/diary_screen.dart';
import '../features/settings/ui/settings_screen.dart';
import '../features/stock/ui/coffee_detail_screen.dart';
import '../features/stock/ui/coffee_form_screen.dart';
import '../features/stock/ui/lot_form_screen.dart';
import '../features/stock/ui/stock_screen.dart';
import 'app_shell.dart';

/// Top-level route paths.
abstract final class AppRoutes {
  static const String diary = '/diary';
  static const String stock = '/stock';
  static const String settings = '/settings';
  static const String coffeeNew = '/coffees/new';

  /// Detail of coffee [id].
  static String coffee(String id) => '/coffees/$id';

  /// Edit form of coffee [id].
  static String coffeeEdit(String id) => '/coffees/$id/edit';

  /// New-bag form of coffee [coffeeId].
  static String lotNew(String coffeeId) => '/coffees/$coffeeId/lots/new';

  /// Edit form of bag [id].
  static String lotEdit(String id) => '/lots/$id/edit';
}

/// The app router: three tabs kept alive in an indexed stack.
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
        path: AppRoutes.coffeeNew,
        builder: (context, state) => const CoffeeFormScreen(),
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
        path: '/coffees/:coffeeId/lots/new',
        builder: (context, state) =>
            LotFormScreen(coffeeId: state.pathParameters['coffeeId']),
      ),
      GoRoute(
        path: '/lots/:lotId/edit',
        builder: (context, state) =>
            LotFormScreen(lotId: state.pathParameters['lotId']),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
