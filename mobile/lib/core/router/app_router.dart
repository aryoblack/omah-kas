import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../network/api_client.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/auth/presentation/screens/family_onboarding_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/budgets/presentation/screens/budgets_screen.dart';
import '../../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../../features/family/presentation/screens/activity_log_screen.dart';
import '../../features/family/presentation/screens/family_management_screen.dart';
import '../../features/reports/presentation/screens/reports_screen.dart';
import '../../features/transactions/presentation/screens/transaction_detail_screen.dart';
import '../../features/transactions/presentation/screens/transaction_form_screen.dart';
import '../../features/transactions/presentation/screens/transaction_list_screen.dart';
import '../../features/wallets/presentation/screens/wallets_screen.dart';
import '../../features/planning/presentation/screens/financial_planning_screen.dart';
import '../sync/sync_conflict_screen.dart';
import '../../shared/widgets/custom_bottom_navigation.dart';

class MainNavigationShell extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const MainNavigationShell({
    super.key,
    required this.navigationShell,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: CustomBottomNavigation(
        currentIndex: navigationShell.currentIndex,
        onTap: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
      ),
    );
  }
}

class _AuthRouterRefreshNotifier extends ChangeNotifier {
  _AuthRouterRefreshNotifier(Ref ref) {
    ref.listen<AuthState>(authNotifierProvider, (previous, next) {
      if (previous?.status != next.status) {
        notifyListeners();
      }
    });
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  ref.watch(offlineBuildProvider);
  final refreshNotifier = _AuthRouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/home',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authNotifierProvider);
      final path = state.matchedLocation;
      final isAuthRoute = path == '/login' || path == '/register';

      if (authState.status == AuthStatus.unauthenticated ||
          authState.status == AuthStatus.initial) {
        return isAuthRoute ? null : '/login';
      }

      if (authState.status == AuthStatus.onboardingFamily) {
        return path == '/onboarding-family' ? null : '/onboarding-family';
      }

      if (authState.status == AuthStatus.authenticated && isAuthRoute) {
        return '/home';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      if (!ref.read(isOfflineBuildProvider))
        GoRoute(
          path: '/register',
          builder: (context, state) => const RegisterScreen(),
        ),
      GoRoute(
        path: '/onboarding-family',
        builder: (context, state) => const FamilyOnboardingScreen(),
      ),
      GoRoute(
        path: '/wallets',
        builder: (context, state) => const WalletsScreen(),
      ),
      if (!ref.read(isOfflineBuildProvider))
        GoRoute(
          path: '/budgets',
          builder: (context, state) => const BudgetsScreen(),
        ),
      if (!ref.read(isOfflineBuildProvider))
        GoRoute(
          path: '/activity-logs',
          builder: (context, state) => const ActivityLogScreen(),
        ),
      if (!ref.read(isOfflineBuildProvider))
        GoRoute(
          path: '/sync-center',
          builder: (context, state) => const SyncConflictResolutionScreen(),
        ),
      if (!ref.read(isOfflineBuildProvider))
        GoRoute(
          path: '/planning',
          builder: (context, state) => const FinancialPlanningScreen(),
        ),
      GoRoute(
        path: '/transactions/:uuid',
        builder: (context, state) => TransactionDetailScreen(
          transactionUuid: state.pathParameters['uuid'] ?? '',
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainNavigationShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/transactions',
                builder: (context, state) => const TransactionListScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/add-transaction',
                builder: (context, state) => const TransactionFormScreen(),
              ),
            ],
          ),
          if (!ref.read(isOfflineBuildProvider))
            StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/reports',
                builder: (context, state) => const ReportsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/family',
                builder: (context, state) => const FamilyManagementScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
