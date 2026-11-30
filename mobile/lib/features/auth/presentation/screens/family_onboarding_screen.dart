import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/network/api_client.dart';
import '../../../../shared/widgets/fintech_buttons.dart';
import '../providers/auth_provider.dart';

class FamilyOnboardingScreen extends ConsumerStatefulWidget {
  const FamilyOnboardingScreen({super.key});

  @override
  ConsumerState<FamilyOnboardingScreen> createState() =>
      _FamilyOnboardingScreenState();
}

class _FamilyOnboardingScreenState
    extends ConsumerState<FamilyOnboardingScreen> {
  final _familyNameController = TextEditingController();
  final _inviteCodeController = TextEditingController();
  bool _isJoinMode = false;

  @override
  void dispose() {
    _familyNameController.dispose();
    _inviteCodeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final notifier = ref.read(authNotifierProvider.notifier);
    bool success = false;

    if (_isJoinMode) {
      if (_inviteCodeController.text.trim().isEmpty) {
        return;
      }
      success = await notifier.acceptInvitation(
        _inviteCodeController.text.trim(),
      );
    } else {
      if (_familyNameController.text.trim().isEmpty) {
        return;
      }
      success = await notifier.createFamily(
        _familyNameController.text.trim(),
      );
    }

    if (mounted && success) {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(offlineBuildProvider);
    final authState = ref.watch(authNotifierProvider);
    final theme = Theme.of(context);
    final primary = AppColors.primaryOf(context);
    final offline = ref.watch(isOfflineBuildProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Persiapan Keluarga'),
        actions: [
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () async {
              final confirmed = await ConfirmationDialog.show(
                context,
                title: 'Keluar dari OmahKas?',
                message: 'Apakah Anda yakin ingin keluar dari akun ini?',
                confirmLabel: 'Keluar',
                cancelLabel: 'Batal',
                isDestructive: true,
              );
              if (!confirmed || !context.mounted) {
                return;
              }
              await ref.read(authNotifierProvider.notifier).logout();
              if (context.mounted) {
                context.go('/login');
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: AppColors.softTint(context, primary),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        Icons.family_restroom_rounded,
                        size: 30,
                        color: primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    offline ? 'Ubah ruang keuangan' : 'Selamat Datang, ${authState.user?.name ?? 'Anggota'}!',
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Buat ruang keuangan keluarga baru atau bergabung menggunakan kode undangan.',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  if (!offline) Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceOf(context),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      border: Border.all(color: AppColors.borderOf(context)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _ModeTab(
                            label: 'Buat Baru',
                            icon: Icons.add_home_outlined,
                            selected: !_isJoinMode,
                            onTap: () => setState(() => _isJoinMode = false),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: _ModeTab(
                            label: 'Gabung Kode',
                            icon: Icons.qr_code_rounded,
                            selected: _isJoinMode,
                            onTap: () => setState(() => _isJoinMode = true),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!offline) const SizedBox(height: AppSpacing.xl),
                  if (authState.errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.softTint(context, AppColors.expense),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: Text(
                        authState.errorMessage!,
                        style: const TextStyle(
                          color: AppColors.expense,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                  if (offline) ...[
                    TextField(
                      controller: _familyNameController,
                      decoration: const InputDecoration(labelText: 'Nama ruang keuangan'),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    PrimaryButton(
                      label: 'Mulai menggunakan OmahKas',
                      icon: Icons.lock_outline_rounded,
                      onPressed: _submit,
                    ),
                  ] else if (!_isJoinMode) ...[
                    TextField(
                      key: const Key('onboarding_family_name_field'),
                      controller: _familyNameController,
                      decoration: const InputDecoration(
                        labelText: 'Nama Keluarga',
                        hintText: 'Contoh: Keluarga Budi Santoso',
                        prefixIcon: Icon(Icons.family_restroom_rounded),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    PrimaryButton(
                      key: const Key('onboarding_create_family_button'),
                      label: 'Buat Ruang Keluarga (IDR)',
                      icon: Icons.check_circle_outline_rounded,
                      isLoading: authState.isLoading,
                      onPressed: authState.isLoading ? null : _submit,
                    ),
                  ] else ...[
                    TextField(
                      key: const Key('onboarding_invite_code_field'),
                      controller: _inviteCodeController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Kode Undangan',
                        hintText: 'Contoh: FF-ABCD-1234',
                        prefixIcon: Icon(Icons.vpn_key_outlined),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    PrimaryButton(
                      key: const Key('onboarding_join_family_button'),
                      label: 'Gabung ke Keluarga',
                      icon: Icons.group_add_outlined,
                      isLoading: authState.isLoading,
                      onPressed: authState.isLoading ? null : _submit,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 17,
              color:
                  selected ? Colors.white : theme.textTheme.bodyMedium?.color,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? Colors.white
                      : theme.textTheme.bodyMedium?.color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
