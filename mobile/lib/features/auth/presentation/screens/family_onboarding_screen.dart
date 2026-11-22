import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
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
    final authState = ref.watch(authNotifierProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Persiapan Keluarga'),
        actions: [
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () async {
              await ref.read(authNotifierProvider.notifier).logout();
              if (context.mounted) {
                context.go('/login');
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Selamat Datang, ${authState.user?.name ?? 'Anggota'}!',
                style: theme.textTheme.headlineMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Buat ruang keuangan keluarga baru atau bergabung ke keluarga yang sudah ada menggunakan kode undangan.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpacing.xl),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('Buat Keluarga Baru'),
                    icon: Icon(Icons.add_home_outlined),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('Gabung Kode Undangan'),
                    icon: Icon(Icons.qr_code_rounded),
                  ),
                ],
                selected: {_isJoinMode},
                onSelectionChanged: (selection) {
                  setState(() {
                    _isJoinMode = selection.first;
                  });
                },
              ),
              const SizedBox(height: AppSpacing.xl),
              if (authState.errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.expenseSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    authState.errorMessage!,
                    style: const TextStyle(color: AppColors.expense),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              if (!_isJoinMode) ...[
                TextField(
                  key: const Key('onboarding_family_name_field'),
                  controller: _familyNameController,
                  decoration: const InputDecoration(
                    labelText: 'Nama Keluarga (Contoh: Keluarga Budi)',
                    prefixIcon: Icon(Icons.family_restroom_rounded),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                ElevatedButton(
                  key: const Key('onboarding_create_family_button'),
                  onPressed: authState.isLoading ? null : _submit,
                  child: const Text('Buat Ruang Keluarga (Mata Uang IDR)'),
                ),
              ] else ...[
                TextField(
                  key: const Key('onboarding_invite_code_field'),
                  controller: _inviteCodeController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Kode Undangan (Contoh: FF-ABCD-1234)',
                    prefixIcon: Icon(Icons.vpn_key_outlined),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                ElevatedButton(
                  key: const Key('onboarding_join_family_button'),
                  onPressed: authState.isLoading ? null : _submit,
                  child: const Text('Gabung ke Keluarga'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
