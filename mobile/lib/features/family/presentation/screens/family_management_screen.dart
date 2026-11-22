import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../auth/data/repositories/auth_repository_impl.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../dashboard/presentation/screens/dashboard_screen.dart';
import '../../../transactions/presentation/screens/transaction_list_screen.dart';
import '../../../wallets/presentation/screens/wallets_screen.dart';

final familyMembersProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final activeFamily = ref.watch(authNotifierProvider).activeFamily;
  if (activeFamily == null) {
    return const [];
  }
  return ref
      .watch(authRepositoryProvider)
      .fetchFamilyMembers(activeFamily.id);
});

class FamilyManagementScreen extends ConsumerWidget {
  const FamilyManagementScreen({super.key});

  Future<void> _showInviteDialog(
    BuildContext context,
    WidgetRef ref,
    int familyId,
  ) async {
    final emailCtrl = TextEditingController();
    String selectedRole = 'member';

    final generatedCode = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Undang Anggota Keluarga'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email Anggota (Opsional)',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    initialValue: selectedRole,
                    decoration: const InputDecoration(
                      labelText: 'Peran Anggota',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'admin',
                        child: Text('Admin (Pengelola Keuangan)'),
                      ),
                      DropdownMenuItem(
                        value: 'member',
                        child: Text('Member (Anggota Aktif)'),
                      ),
                      DropdownMenuItem(
                        value: 'viewer',
                        child: Text('Viewer (Hanya Lihat)'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedRole = val);
                      }
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final code = await ref
                        .read(authRepositoryProvider)
                        .createInvitation(
                          familyId: familyId,
                          role: selectedRole,
                          email: emailCtrl.text.trim(),
                        );
                    if (ctx.mounted) {
                      Navigator.of(ctx).pop(code);
                    }
                  },
                  child: const Text('Buat Kode Undangan'),
                ),
              ],
            );
          },
        );
      },
    );

    if (generatedCode != null &&
        generatedCode.isNotEmpty &&
        context.mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Kode Undangan Berhasil Dibuat'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Bagikan kode undangan berikut kepada anggota keluarga Anda:',
              ),
              const SizedBox(height: AppSpacing.md),
              SelectableText(
                generatedCode,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Tutup'),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authNotifierProvider);
    final user = authState.user;
    final activeFamily = authState.activeFamily;
    final membersAsync = ref.watch(familyMembersProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Keluarga & Hak Akses'),
        actions: [
          IconButton(
            tooltip: 'Keluar Akun',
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
      body: ListView(
        padding: AppSpacing.screenPadding,
        children: [
          Card(
            child: Padding(
              padding: AppSpacing.cardPadding,
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: AppColors.primaryLight,
                    child: Text(
                      (user?.name.isNotEmpty == true)
                          ? user!.name[0].toUpperCase()
                          : 'U',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.name ?? 'Pengguna',
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          user?.email ?? '',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Chip(
                    label: Text(
                      (activeFamily?.roleSlug ?? 'member').toUpperCase(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Keluarga Aktif & Perpindahan',
                style: theme.textTheme.titleMedium,
              ),
              TextButton.icon(
                onPressed: () => context.push('/onboarding-family'),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Tambah / Gabung'),
              ),
            ],
          ),
          if (user != null)
            ...user.families.map((fam) {
              final isSelected = fam.id == activeFamily?.id;
              return Card(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: ListTile(
                  leading: Icon(
                    isSelected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    color: AppColors.primary,
                  ),
                  title: Text(fam.name),
                  subtitle: Text(
                    'Peran: ${fam.roleSlug.toUpperCase()} • Mata Uang: ${fam.currencyCode}',
                  ),
                  onTap: isSelected
                      ? null
                      : () async {
                          await ref
                              .read(authNotifierProvider.notifier)
                              .switchActiveFamily(fam.id);
                          ref.invalidate(dashboardSummaryProvider);
                          ref.invalidate(walletsListProvider);
                          ref.invalidate(transactionsListProvider);
                          ref.invalidate(familyMembersProvider);
                        },
                ),
              );
            }),
          const SizedBox(height: AppSpacing.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Anggota Keluarga (${activeFamily?.name ?? ''})',
                style: theme.textTheme.titleMedium,
              ),
              if (activeFamily != null)
                TextButton.icon(
                  onPressed: () =>
                      _showInviteDialog(context, ref, activeFamily.id),
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                  label: const Text('Undang'),
                ),
            ],
          ),
          membersAsync.when(
            loading: () => const SkeletonLoadingList(itemCount: 3),
            error: (err, _) => ErrorStateView(
              message: err.toString(),
              onRetry: () => ref.invalidate(familyMembersProvider),
            ),
            data: (members) => Column(
              children: members.map((m) {
                final userMap =
                    (m['user'] as Map<String, dynamic>?) ??
                    <String, dynamic>{};
                final roleSlug = (m['role_slug'] ?? 'member').toString();
                return Card(
                  margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.person_outline),
                    ),
                    title: Text((userMap['name'] ?? 'Anggota').toString()),
                    subtitle: Text((userMap['email'] ?? '').toString()),
                    trailing: Chip(label: Text(roleSlug.toUpperCase())),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
