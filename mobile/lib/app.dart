import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/router/app_router.dart';
import 'core/security/biometric_lock_service.dart';
import 'core/sync/connectivity_sync_listener.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_spacing.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_mode_provider.dart';
import 'core/network/api_client.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'shared/widgets/fintech_buttons.dart';

class FamilyFinanceApp extends ConsumerStatefulWidget {
  const FamilyFinanceApp({super.key});

  @override
  ConsumerState<FamilyFinanceApp> createState() => _FamilyFinanceAppState();
}

class _FamilyFinanceAppState extends ConsumerState<FamilyFinanceApp>
    with WidgetsBindingObserver {
  bool _isLocked = false;
  bool _isAuthenticating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(offlineBuildProvider.future);
      await ref.read(authNotifierProvider.notifier).checkSession();
      ref.read(connectivitySyncCoordinatorProvider).start();
      final enabled =
          await ref.read(biometricLockServiceProvider).isLockEnabled();
      if (enabled && mounted) {
        setState(() => _isLocked = true);
        _unlock();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused &&
        !_isAuthenticating &&
        ref.read(biometricLockEnabledProvider)) {
      if (mounted && !_isLocked) {
        setState(() => _isLocked = true);
      }
    } else if (state == AppLifecycleState.resumed &&
        _isLocked &&
        !_isAuthenticating) {
      _unlock();
    }
  }

  Future<void> _unlock() async {
    if (_isAuthenticating) {
      return;
    }
    _isAuthenticating = true;
    try {
      final ok = await ref.read(biometricLockServiceProvider).authenticate();
      if (ok && mounted) {
        setState(() => _isLocked = false);
      }
    } finally {
      _isAuthenticating = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: 'OmahKas',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        if (!_isLocked) {
          return child ?? const SizedBox.shrink();
        }
        return Stack(
          children: [
            child ?? const SizedBox.shrink(),
            Positioned.fill(
              child: Scaffold(
                body: SafeArea(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.xxl),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: Image.asset(
                                'assets/images/logo.png',
                                width: 72,
                                height: 72,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            const Text(
                              'OmahKas Terkunci',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            const Text(
                              'Verifikasi sidik jari atau PIN perangkat untuk melanjutkan.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textSecondaryLight,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xl),
                            PrimaryButton(
                              label: 'Buka Kunci',
                              icon: Icons.fingerprint_rounded,
                              onPressed: _unlock,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
