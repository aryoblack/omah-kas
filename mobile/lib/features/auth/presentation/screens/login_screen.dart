import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/security/biometric_lock_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/fintech_buttons.dart';
import '../providers/auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _canUseBiometricLogin = false;
  final _offlineNameController = TextEditingController();
  final _offlineFamilyController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _checkBiometricLoginAvailability();
  }

  Future<void> _checkBiometricLoginAvailability() async {
    final bio = ref.read(biometricLockServiceProvider);
    final available = await bio.isBiometricAvailable();
    final hasCreds = available && await bio.hasBiometricLoginCredentials();
    if (mounted) {
      setState(() {
        _canUseBiometricLogin = hasCreds;
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _offlineNameController.dispose();
    _offlineFamilyController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final success = await ref.read(authNotifierProvider.notifier).login(
          email: email,
          password: password,
        );

    if (!mounted) {
      return;
    }

    if (success) {
      final bio = ref.read(biometricLockServiceProvider);
      if (await bio.isBiometricAvailable()) {
        await bio.saveBiometricLoginCredentials(
          email: email,
          password: password,
        );
      }
      if (!mounted) {
        return;
      }
      final authState = ref.read(authNotifierProvider);
      if (authState.status == AuthStatus.onboardingFamily) {
        context.go('/onboarding-family');
      } else {
        context.go('/home');
      }
    }
  }

  Future<void> _loginWithBiometrics() async {
    final bio = ref.read(biometricLockServiceProvider);
    final creds = await bio.getBiometricLoginCredentials();
    if (creds == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Silakan login dengan email & sandi sekali untuk mengaktifkan Login Biometrik.',
            ),
          ),
        );
      }
      return;
    }

    final verified = await bio.authenticate(
      reason: 'Verifikasi sidik jari atau wajah untuk masuk ke OmahKas',
    );
    if (!verified || !mounted) {
      return;
    }

    final success = await ref.read(authNotifierProvider.notifier).login(
          email: creds.email,
          password: creds.password,
        );
    if (!mounted) {
      return;
    }
    if (success) {
      final authState = ref.read(authNotifierProvider);
      if (authState.status == AuthStatus.onboardingFamily) {
        context.go('/onboarding-family');
      } else {
        context.go('/home');
      }
    }
  }

  Future<void> _showForgotPasswordDialog(BuildContext context) async {
    final emailCtrl = TextEditingController(text: _emailController.text.trim());
    final tokenCtrl = TextEditingController();
    final newPasswordCtrl = TextEditingController();
    final confirmPasswordCtrl = TextEditingController();

    bool showResetStep = false;
    bool isSubmitting = false;
    bool obscureNew = true;
    String? inlineError;
    String? inlineInfo;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            showResetStep ? 'Masukkan Kode Reset' : 'Reset Kata Sandi',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  showResetStep
                      ? 'Masukkan kode 8 karakter yang dikirim ke email Anda beserta kata sandi baru.'
                      : 'Masukkan email akun Anda untuk menerima kode reset kata sandi secara otomatis.',
                ),
                const SizedBox(height: AppSpacing.md),
                if (inlineInfo != null) ...[
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: Text(
                      inlineInfo!,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                if (inlineError != null) ...[
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: AppColors.expense.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: Text(
                      inlineError!,
                      style: const TextStyle(
                        color: AppColors.expense,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  enabled: !isSubmitting,
                  decoration: const InputDecoration(
                    labelText: 'Alamat Email',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
                if (showResetStep) ...[
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: tokenCtrl,
                    textCapitalization: TextCapitalization.characters,
                    enabled: !isSubmitting,
                    decoration: const InputDecoration(
                      labelText: 'Kode Reset (dari Email)',
                      prefixIcon: Icon(Icons.vpn_key_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: newPasswordCtrl,
                    obscureText: obscureNew,
                    enabled: !isSubmitting,
                    decoration: InputDecoration(
                      labelText: 'Kata Sandi Baru (min. 8 karakter)',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscureNew
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () => setDialogState(
                          () => obscureNew = !obscureNew,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: confirmPasswordCtrl,
                    obscureText: obscureNew,
                    enabled: !isSubmitting,
                    decoration: const InputDecoration(
                      labelText: 'Konfirmasi Kata Sandi Baru',
                      prefixIcon: Icon(Icons.lock_reset_rounded),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: isSubmitting
                        ? null
                        : () => setDialogState(() {
                              showResetStep = !showResetStep;
                              inlineError = null;
                            }),
                    child: Text(
                      showResetStep
                          ? 'Kirim ulang kode ke email'
                          : 'Sudah punya kode reset?',
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final email = emailCtrl.text.trim();
                      if (email.isEmpty || !email.contains('@')) {
                        setDialogState(
                          () => inlineError = 'Masukkan alamat email yang valid.',
                        );
                        return;
                      }

                      if (!showResetStep) {
                        setDialogState(() {
                          isSubmitting = true;
                          inlineError = null;
                          inlineInfo = null;
                        });
                        try {
                          await ref.read(apiClientProvider).post(
                            '/auth/forgot-password',
                            data: {'email': email},
                          );
                          setDialogState(() {
                            isSubmitting = false;
                            showResetStep = true;
                            inlineInfo =
                                'Kode reset telah dikirim ke $email. Cek kotak masuk atau folder spam Anda.';
                          });
                        } catch (e) {
                          setDialogState(() {
                            isSubmitting = false;
                            inlineError = e.toString();
                          });
                        }
                        return;
                      }

                      final token = tokenCtrl.text.trim().toUpperCase();
                      final newPassword = newPasswordCtrl.text;
                      final confirmPassword = confirmPasswordCtrl.text;
                      if (token.isEmpty) {
                        setDialogState(
                          () => inlineError = 'Masukkan kode reset dari email Anda.',
                        );
                        return;
                      }
                      if (newPassword.length < 8) {
                        setDialogState(
                          () => inlineError =
                              'Kata sandi baru minimal 8 karakter.',
                        );
                        return;
                      }
                      if (newPassword != confirmPassword) {
                        setDialogState(
                          () => inlineError =
                              'Konfirmasi kata sandi tidak sesuai.',
                        );
                        return;
                      }

                      setDialogState(() {
                        isSubmitting = true;
                        inlineError = null;
                      });
                      try {
                        await ref.read(apiClientProvider).post(
                          '/auth/reset-password',
                          data: {
                            'email': email,
                            'token': token,
                            'password': newPassword,
                            'password_confirmation': confirmPassword,
                          },
                        );
                        if (ctx.mounted) {
                          Navigator.of(ctx).pop();
                        }
                        if (context.mounted) {
                          _emailController.text = email;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Kata sandi berhasil diatur ulang. Silakan login kembali.',
                              ),
                              backgroundColor: AppColors.primary,
                            ),
                          );
                        }
                      } catch (e) {
                        setDialogState(() {
                          isSubmitting = false;
                          inlineError = e.toString();
                        });
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(showResetStep ? 'Simpan Sandi' : 'Kirim Kode'),
            ),
          ],
        ),
      ),
    );

    emailCtrl.dispose();
    tokenCtrl.dispose();
    newPasswordCtrl.dispose();
    confirmPasswordCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(offlineBuildProvider);
    final authState = ref.watch(authNotifierProvider);
    final theme = Theme.of(context);
    final primary = AppColors.primaryOf(context);
    final offline = ref.watch(isOfflineBuildProvider);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: primary.withValues(alpha: 0.18),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: Image.asset(
                            'assets/images/logo.png',
                            width: 76,
                            height: 76,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'OmahKas',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Kelola keuangan keluarga secara kolaboratif & aman',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    if (offline) ...[
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                          border: Border.all(color: AppColors.borderOf(context)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Mulai secara offline', style: theme.textTheme.titleMedium),
                            const SizedBox(height: AppSpacing.md),
                            TextField(
                              controller: _offlineNameController,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Nama Anda',
                                prefixIcon: Icon(Icons.person_outline_rounded),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            TextField(
                              controller: _offlineFamilyController,
                              textInputAction: TextInputAction.done,
                              decoration: const InputDecoration(
                                labelText: 'Nama ruang keuangan',
                                prefixIcon: Icon(
                                  Icons.account_balance_wallet_outlined,
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            PrimaryButton(
                              label: 'Mulai menggunakan OmahKas',
                              icon: Icons.lock_outline_rounded,
                              onPressed: () async {
                                final ok = await ref
                                    .read(authNotifierProvider.notifier)
                                    .setupOffline(
                                      name: _offlineNameController.text,
                                      family: _offlineFamilyController.text,
                                    );
                                if (!context.mounted) return;
                                if (ok) {
                                  context.go('/home');
                                } else {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Nama Anda dan nama ruang keuangan wajib diisi.',
                                      ),
                                      backgroundColor: AppColors.expense,
                                    ),
                                  );
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ] else Container(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceOf(context),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusLg),
                        border: Border.all(color: AppColors.borderOf(context)),
                        boxShadow: AppSpacing.subtleCardShadow(context),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Masuk ke Akun Anda',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Gunakan email dan kata sandi terdaftar.',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          if (authState.errorMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(
                                color: AppColors.softTint(
                                  context,
                                  AppColors.expense,
                                ),
                                borderRadius:
                                    BorderRadius.circular(AppSpacing.radiusSm),
                                border: Border.all(
                                  color:
                                      AppColors.expense.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.error_outline_rounded,
                                    color: AppColors.expense,
                                    size: 18,
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      authState.errorMessage!,
                                      style: const TextStyle(
                                        color: AppColors.expense,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                          ],
                          TextFormField(
                            key: const Key('login_email_field'),
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: 'Alamat Email',
                              hintText: 'contoh@email.com',
                              prefixIcon: Icon(Icons.email_outlined),
                            ),
                            validator: (val) {
                              if (val == null || val.trim().isEmpty) {
                                return 'Email wajib diisi';
                              }
                              if (!val.contains('@')) {
                                return 'Format email tidak valid';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          TextFormField(
                            key: const Key('login_password_field'),
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            textInputAction: TextInputAction.done,
                            autofillHints: const [AutofillHints.password],
                            onFieldSubmitted: (_) {
                              if (!authState.isLoading) {
                                _submit();
                              }
                            },
                            decoration: InputDecoration(
                              labelText: 'Kata Sandi',
                              prefixIcon:
                                  const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _obscurePassword = !_obscurePassword;
                                  });
                                },
                              ),
                            ),
                            validator: (val) {
                              if (val == null || val.isEmpty) {
                                return 'Kata sandi wajib diisi';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => _showForgotPasswordDialog(context),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.xs,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text('Lupa Kata Sandi?'),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          PrimaryButton(
                            key: const Key('login_submit_button'),
                            label: 'Masuk ke Akun',
                            icon: Icons.login_rounded,
                            isLoading: authState.isLoading,
                            onPressed: authState.isLoading ? null : _submit,
                          ),
                          if (_canUseBiometricLogin) ...[
                            const SizedBox(height: AppSpacing.md),
                            OutlinedButton.icon(
                              key: const Key('login_biometric_button'),
                              onPressed: authState.isLoading
                                  ? null
                                  : _loginWithBiometrics,
                              icon: const Icon(Icons.fingerprint_rounded),
                              label: const Text('Masuk dengan Biometrik'),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!offline) const SizedBox(height: AppSpacing.lg),
                    if (!offline) Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Belum punya akun?',
                          style: theme.textTheme.bodyMedium,
                        ),
                        TextButton(
                          key: const Key('goto_register_button'),
                          onPressed: () => context.go('/register'),
                          child: const Text('Daftar Sekarang'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
