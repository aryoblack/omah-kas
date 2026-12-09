import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show LicenseEntry, LicenseParagraph, LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/security/biometric_lock_service.dart';
import '../../../../core/security/secure_storage_service.dart';
import '../../../../core/sync/sync_engine.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/theme_mode_provider.dart';
import '../../../../core/update/app_update_dialog.dart';
import '../../../../core/update/app_update_service.dart';
import '../../../../shared/widgets/fintech_buttons.dart';
import '../../../../shared/widgets/section_header.dart';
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
              content: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email Anggota (Opsional)',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      DropdownButtonFormField<String>(
                        initialValue: selectedRole,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Peran Anggota',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'admin',
                            child: Text(
                              'Admin (Pengelola Keuangan)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'member',
                            child: Text(
                              'Member (Anggota Aktif)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'viewer',
                            child: Text(
                              'Viewer (Hanya Lihat)',
                              overflow: TextOverflow.ellipsis,
                            ),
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
                ),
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

  Future<void> _showEditFamilyNameDialog(
    BuildContext context,
    WidgetRef ref,
    int familyId,
    String currentName,
  ) async {
    final ctrl = TextEditingController(text: currentName);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Nama Keluarga'),
        content: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: TextField(
            controller: ctrl,
            decoration: const InputDecoration(
              labelText: 'Nama Keluarga',
              prefixIcon: Icon(Icons.family_restroom_outlined),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) {
                return;
              }
              try {
                await ref.read(apiClientProvider).put(
                  '/families/$familyId',
                  data: {'name': ctrl.text.trim()},
                );
                if (ctx.mounted) {
                  Navigator.of(ctx).pop(true);
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(
                      content: Text('Gagal memperbarui nama keluarga: $e'),
                      backgroundColor: AppColors.expense,
                    ),
                  );
                }
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (saved == true) {
      await ref.read(authNotifierProvider.notifier).checkSession();
      ref.invalidate(dashboardSummaryProvider);
    }
  }

  Future<void> _showManageMemberDialog(
    BuildContext context,
    WidgetRef ref,
    int familyId,
    Map<String, dynamic> member,
  ) async {
    final memberId = member['id'];
    final userMap =
        (member['user'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final memberName = (userMap['name'] ?? 'Anggota').toString();
    String selectedRole = (member['role_slug'] ?? 'member').toString();
    if (selectedRole == 'owner') {
      return;
    }

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Kelola $memberName'),
          content: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: DropdownButtonFormField<String>(
              initialValue: selectedRole,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Peran Anggota'),
              items: const [
                DropdownMenuItem(value: 'admin', child: Text('Admin')),
                DropdownMenuItem(value: 'member', child: Text('Member')),
                DropdownMenuItem(value: 'viewer', child: Text('Viewer')),
              ],
              onChanged: (v) {
                if (v != null) {
                  setDialogState(() => selectedRole = v);
                }
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('remove'),
              style: TextButton.styleFrom(foregroundColor: AppColors.expense),
              child: const Text('Keluarkan'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop('save'),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (action == 'save') {
      try {
        await ref.read(apiClientProvider).put(
          '/families/$familyId/members/$memberId',
          data: {'role': selectedRole},
        );
        ref.invalidate(familyMembersProvider);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Peran anggota berhasil diperbarui.'),
              backgroundColor: AppColors.primary,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Gagal memperbarui peran anggota: $e'),
              backgroundColor: AppColors.expense,
            ),
          );
        }
      }
    } else if (action == 'remove' && context.mounted) {
      final confirmed = await ConfirmationDialog.show(
        context,
        title: 'Keluarkan Anggota?',
        message: '$memberName akan dikeluarkan dari keluarga ini.',
        confirmLabel: 'Keluarkan',
        cancelLabel: 'Batal',
        isDestructive: true,
      );
      if (confirmed) {
        try {
          await ref
              .read(apiClientProvider)
              .delete('/families/$familyId/members/$memberId');
          ref.invalidate(familyMembersProvider);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Anggota berhasil dikeluarkan.'),
                backgroundColor: AppColors.primary,
              ),
            );
          }
        } catch (e) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Gagal mengeluarkan anggota: $e'),
                backgroundColor: AppColors.expense,
              ),
            );
          }
        }
      }
    }
  }

  Future<void> _showEditProfileDialog(
    BuildContext context,
    WidgetRef ref,
    String currentName,
  ) async {
    final nameCtrl = TextEditingController(text: currentName);
    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Profil'),
        content: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: TextField(
            controller: nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Nama Lengkap',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) {
                return;
              }
              try {
                await ref.read(apiClientProvider).put(
                  '/auth/profile',
                  data: {'name': nameCtrl.text.trim()},
                );
                if (ctx.mounted) {
                  Navigator.of(ctx).pop(true);
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(
                      content: Text('Gagal memperbarui profil: $e'),
                      backgroundColor: AppColors.expense,
                    ),
                  );
                }
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (updated == true) {
      await ref.read(authNotifierProvider.notifier).checkSession();
    }
  }

  Future<void> _showEditOfflineProfile(
    BuildContext context,
    WidgetRef ref,
    String currentName,
    String currentFamily,
  ) async {
    final name = TextEditingController(text: currentName);
    final family = TextEditingController(text: currentFamily);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Profil & ruang keuangan'),
        content: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Nama Anda',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: family,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Nama ruang keuangan',
                    prefixIcon: Icon(Icons.account_balance_wallet_outlined),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    final cleanName = name.text.trim();
    final cleanFamily = family.text.trim();
    name.dispose();
    family.dispose();
    if (saved == true && cleanName.isNotEmpty && cleanFamily.isNotEmpty) {
      await ref
          .read(secureStorageProvider)
          .saveOfflineProfile(cleanName, cleanFamily);
      await ref.read(authNotifierProvider.notifier).checkSession();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(offlineBuildProvider);
    final authState = ref.watch(authNotifierProvider);
    final user = authState.user;
    final activeFamily = authState.activeFamily;
    final membersAsync = ref.watch(familyMembersProvider);
    final offline = ref.watch(isOfflineBuildProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(offline ? 'Aplikasi & Profil' : 'Keluarga & Hak Akses'),
        actions: [
          if (!offline) IconButton(
            tooltip: 'Keluar Akun',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () async {
              final confirmed = await ConfirmationDialog.show(
                context,
                title: 'Keluar dari OmahKas?',
                message:
                    'Anda akan keluar dari akun ini. Pastikan transaksi offline sudah tersinkron.',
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
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: AppSpacing.screenPadding,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceOf(context),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: AppColors.borderOf(context)),
                    boxShadow: AppSpacing.subtleCardShadow(context),
                  ),
                  padding: AppSpacing.cardPadding,
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: AppColors.softTint(
                          context,
                          AppColors.primaryOf(context),
                        ),
                        child: Text(
                          (user?.name.isNotEmpty == true)
                              ? user!.name[0].toUpperCase()
                              : 'U',
                          style: TextStyle(
                            color: AppColors.primaryOf(context),
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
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
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              user?.email ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      _RoleBadge(
                        roleSlug: activeFamily?.roleSlug ?? 'member',
                      ),
                      IconButton(
                        tooltip: 'Edit Profil',
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: offline
                            ? () => _showEditOfflineProfile(
                                  context, ref, user?.name ?? '', activeFamily?.name ?? '',
                                )
                            : () => _showEditProfileDialog(context, ref, user?.name ?? ''),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                if (!offline) SectionHeader(
                  title: 'Keluarga Aktif',
                  trailing: TextButton.icon(
                    onPressed: () => context.push('/onboarding-family'),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Tambah / Gabung'),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                if (!offline && user != null)
                  ...user.families.map((fam) {
                    final isSelected = fam.id == activeFamily?.id;
                    final primary = AppColors.primaryOf(context);
                    return Container(
                      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceOf(context),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(
                          color: isSelected
                              ? primary
                              : AppColors.borderOf(context),
                          width: isSelected ? 1.4 : 1,
                        ),
                        boxShadow: AppSpacing.subtleCardShadow(context),
                      ),
                      child: ListTile(
                        leading: Icon(
                          isSelected
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_off_rounded,
                          color: primary,
                        ),
                        title: Text(
                          fam.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        subtitle: Text(
                          'Peran: ${fam.roleSlug.toUpperCase()} • ${fam.currencyCode}',
                          style: theme.textTheme.bodySmall,
                        ),
                        trailing: fam.roleSlug == 'owner'
                            ? IconButton(
                                tooltip: 'Edit Nama Keluarga',
                                icon:
                                    const Icon(Icons.edit_outlined, size: 18),
                                onPressed: () => _showEditFamilyNameDialog(
                                  context,
                                  ref,
                                  fam.id,
                                  fam.name,
                                ),
                              )
                            : null,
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
                if (!offline) SectionHeader(
                  title: 'Anggota (${activeFamily?.name ?? ''})',
                  trailing: activeFamily != null
                      ? FilledButton.tonalIcon(
                          onPressed: () =>
                              _showInviteDialog(context, ref, activeFamily.id),
                          icon: const Icon(
                            Icons.person_add_alt_1_outlined,
                            size: 16,
                          ),
                          label: const Text('Undang'),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: 6,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        )
                      : null,
                ),
                const SizedBox(height: AppSpacing.sm),
                if (!offline) membersAsync.when(
                  loading: () => const LoadingSkeleton(itemCount: 3),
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
                      final memberName =
                          (userMap['name'] ?? 'Anggota').toString();
                      final memberEmail = (userMap['email'] ?? '').toString();
                      return Container(
                        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(color: AppColors.borderOf(context)),
                          boxShadow: AppSpacing.subtleCardShadow(context),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.md,
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: AppColors.softTint(
                                context,
                                AppColors.primaryOf(context),
                              ),
                              child: Icon(
                                Icons.person_outline_rounded,
                                color: AppColors.primaryOf(context),
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    memberName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelLarge,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    memberEmail,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            _RoleBadge(roleSlug: roleSlug),
                            if (activeFamily != null &&
                                activeFamily.roleSlug == 'owner' &&
                                roleSlug != 'owner')
                              IconButton(
                                tooltip: 'Kelola Anggota',
                                icon: const Icon(
                                  Icons.more_vert_rounded,
                                  size: 18,
                                ),
                                onPressed: () => _showManageMemberDialog(
                                  context,
                                  ref,
                                  activeFamily.id,
                                  m,
                                ),
                              ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                const SectionHeader(title: 'Tampilan & Aplikasi'),
                if (offline) ...[
                  const SizedBox(height: AppSpacing.sm),
                  ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: const Text('Dompet & kategori'),
                    subtitle: const Text('Kelola rekening dan kategori lokal'),
                    onTap: () => context.push('/wallets'),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                if (!offline)
                  Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceOf(context),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(color: AppColors.borderOf(context)),
                    boxShadow: AppSpacing.subtleCardShadow(context),
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppColors.softTint(
                        context,
                        AppColors.secondary,
                      ),
                      child: const Icon(
                        Icons.history_rounded,
                        color: AppColors.secondary,
                        size: 20,
                      ),
                    ),
                    title: const Text('Riwayat Edit & Hapus'),
                    subtitle: const Text(
                      'Audit log perubahan & penghapusan data keluarga',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/activity-logs'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                _ThemeModeSelectorCard(),
                const SizedBox(height: AppSpacing.sm),
                _BiometricLockCard(),
                const SizedBox(height: AppSpacing.sm),
                _AppUpdateCard(),
                const SizedBox(height: AppSpacing.sm),
                const _AppInfoCard(),
                if (!offline && activeFamily != null) ...[
                  const SizedBox(height: AppSpacing.xl),
                  const SectionHeader(title: 'Zona Berbahaya & Reset Data'),
                  const SizedBox(height: AppSpacing.sm),
                  _ResetDataCard(
                    familyId: activeFamily.id,
                    familyName: activeFamily.name,
                    isOwner: activeFamily.roleSlug.toLowerCase() == 'owner',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AppInfoCard extends ConsumerWidget {
  const _AppInfoCard();

  Future<void> _showFeedback(BuildContext context, WidgetRef ref) async {
    final formKey = GlobalKey<FormState>();
    final messageController = TextEditingController();
    var category = 'suggestion';
    var isSaving = false;
    final offline = ref.read(isOfflineBuildProvider);
    final messenger = ScaffoldMessenger.of(context);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Masukan untuk pengembang'),
          content: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Jenis masukan',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'suggestion',
                          child: Text('Saran'),
                        ),
                        DropdownMenuItem(
                          value: 'bug',
                          child: Text('Laporkan kendala'),
                        ),
                        DropdownMenuItem(
                          value: 'other',
                          child: Text('Lainnya'),
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => category = value ?? 'other'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: messageController,
                      minLines: 3,
                      maxLines: 5,
                      maxLength: 5000,
                      decoration: const InputDecoration(
                        labelText: 'Masukan',
                        hintText: 'Tuliskan saran atau kendala yang Anda temui',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        final trimmed = value?.trim() ?? '';
                        if (trimmed.isEmpty) return 'Masukan tidak boleh kosong';
                        if (trimmed.length < 3) {
                          return 'Masukan minimal 3 karakter';
                        }
                        return null;
                      },
                    ),
                    if (offline) ...[
                      const SizedBox(height: AppSpacing.sm),
                      const Text(
                        'Masukan akan dikirim ke server pengembang (perlu koneksi internet).',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setState(() => isSaving = true);
                      final message = messageController.text.trim();
                      final platform = offline
                          ? 'android-offline'
                          : 'android-online';
                      try {
                        final (appVersion, _) = await AppUpdateService(
                          apiClient: ref.read(apiClientProvider),
                          offlineBuild: offline,
                        ).getInstalledVersion();
                        final payload = {
                          'category': category,
                          'message': message,
                          'app_version': appVersion,
                          'platform': platform,
                        };
                        var savedLocallyFallback = false;

                        if (offline) {
                          final configuredBaseUrl = ref.read(apiBaseUrlProvider);
                          final isLocalDefault =
                              configuredBaseUrl.contains('127.0.0.1') ||
                              configuredBaseUrl.contains('localhost');
                          final feedbackBaseUrl = isLocalDefault
                              ? 'https://finance.aryocoding.com/api/v1/'
                              : configuredBaseUrl;
                          final directDio = Dio(
                            BaseOptions(
                              baseUrl: feedbackBaseUrl,
                              connectTimeout: const Duration(seconds: 20),
                              receiveTimeout: const Duration(seconds: 20),
                              headers: const {
                                'Accept': 'application/json',
                                'Content-Type': 'application/json',
                              },
                            ),
                          );
                          try {
                            await directDio.post<Map<String, dynamic>>(
                              'developer-feedback',
                              data: payload,
                            );
                          } on DioException {
                            await ref
                                .read(appDatabaseProvider)
                                .saveDeveloperFeedback(
                                  uuid: const Uuid().v7(),
                                  category: category,
                                  message: message,
                                  appVersion: appVersion,
                                  platform: platform,
                                );
                            savedLocallyFallback = true;
                          }
                        } else {
                          await ref
                              .read(apiClientProvider)
                              .post('/developer-feedback', data: payload);
                        }
                        if (!dialogContext.mounted) return;
                        Navigator.pop(dialogContext);
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              savedLocallyFallback
                                  ? 'Belum ada koneksi internet. Masukan disimpan di perangkat.'
                                  : 'Masukan berhasil dikirim ke pengembang.',
                            ),
                          ),
                        );
                      } catch (error) {
                        setState(() => isSaving = false);
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text('Masukan gagal dikirim: $error'),
                          ),
                        );
                      }
                    },
              child: Text(isSaving ? 'Mengirim…' : 'Kirim'),
            ),
          ],
        ),
      ),
    );
    messageController.dispose();
  }

  Future<void> _showDonation(BuildContext context) async {
    Future<void> copyText(String label, String value) async {
      await Clipboard.setData(ClipboardData(text: value));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$label berhasil disalin.')),
      );
    }

    Future<void> openUrl(String url) async {
      try {
        await const MethodChannel('id.familyfinance.family_finance/updater')
            .invokeMethod<void>('openExternalUrl', {'url': url});
      } on PlatformException {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tautan tidak dapat dibuka saat ini.')),
        );
      }
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Terima kasih sudah memakai OmahKas'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'OmahKas bisa digunakan gratis. Kalau aplikasi ini bermanfaat, '
                'dukungan Anda membantu saya menyiapkan fitur berikutnya.',
              ),
              const SizedBox(height: 18),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.smart_display_outlined),
                title: const Text('Subscribe YouTube'),
                subtitle: const Text('youtube.com/@aryocoding'),
                onTap: () => openUrl(
                  'https://www.youtube.com/@aryocoding?sub_confirmation=1',
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.star_border_rounded),
                title: const Text('Beri ⭐ untuk OmahKas di GitHub'),
                subtitle: const Text('Bantu orang lain menemukan OmahKas'),
                onTap: () => openUrl(
                  'https://github.com/aryoblack/omah-kas',
                ),
              ),
              const Divider(),
              const Text('Atau dukung seikhlasnya melalui transfer:'),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('BCA - SUNARYO'),
                subtitle: const Text('0941051013'),
                trailing: IconButton(
                  tooltip: 'Salin nomor rekening BCA',
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () => copyText('Nomor rekening BCA', '0941051013'),
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Mandiri - SUNARYO'),
                subtitle: const Text('1250010047751'),
                trailing: IconButton(
                  tooltip: 'Salin nomor rekening Mandiri',
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () => copyText(
                    'Nomor rekening Mandiri',
                    '1250010047751',
                  ),
                ),
              ),
              const Divider(),
              const Text('Ada pertanyaan? Hubungi saya melalui WhatsApp.'),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.chat_outlined),
                title: const Text('WhatsApp - 085890344288'),
                trailing: IconButton(
                  tooltip: 'Salin nomor WhatsApp',
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () => copyText('Nomor WhatsApp', '085890344288'),
                ),
                onTap: () => openUrl('https://wa.me/6285890344288'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _showAbout(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(
                'assets/images/logo.png',
                width: 44,
                height: 44,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('OmahKas'),
                  Text(
                    'Pencatatan keuangan keluarga',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'OmahKas membantu Anda dan keluarga mencatat pemasukan, '
              'pengeluaran, rekening, serta anggaran bulanan dengan lebih rapi.',
            ),
            SizedBox(height: 10),
            Text(
              'Pada mode offline, seluruh data keuangan disimpan langsung di '
              'perangkat Anda sehingga tetap bisa digunakan tanpa koneksi internet.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const _OpenSourceLicensesPage(),
                ),
              );
            },
            child: const Text('Lihat Lisensi'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Container(
    decoration: BoxDecoration(
      color: AppColors.surfaceOf(context),
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      border: Border.all(color: AppColors.borderOf(context)),
    ),
    child: Column(children: [
      ListTile(
        leading: const Icon(Icons.info_outline_rounded),
        title: const Text('Tentang OmahKas'),
        subtitle: const Text('Pencatatan keuangan keluarga'),
        onTap: () => _showAbout(context),
      ),
      const Divider(height: 1),
      ListTile(
        leading: const Icon(Icons.feedback_outlined),
        title: const Text('Masukan untuk pengembang'),
        subtitle: const Text('Kirim saran atau laporkan kendala'),
        onTap: () => _showFeedback(context, ref),
      ),
      const Divider(height: 1),
      ListTile(
        leading: const Icon(Icons.favorite_border_rounded),
        title: const Text('Dukung pengembangan'),
        subtitle: const Text('Informasi donasi pengembang'),
        onTap: () => _showDonation(context),
      ),
    ]),
  );
}

class _ThemeModeSelectorCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(themeModeProvider);
    final primary = AppColors.primaryOf(context);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.borderOf(context)),
        boxShadow: AppSpacing.subtleCardShadow(context),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.softTint(context, primary),
                child: Icon(Icons.dark_mode_outlined, color: primary, size: 18),
              ),
              const SizedBox(width: AppSpacing.md),
              const Expanded(
                child: Text(
                  'Tema Tampilan',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              AppFilterChip(
                label: 'Sistem',
                selected: current == ThemeMode.system,
                onSelected: () => ref
                    .read(themeModeProvider.notifier)
                    .setThemeMode(ThemeMode.system),
              ),
              AppFilterChip(
                label: 'Terang',
                icon: Icons.light_mode_outlined,
                selected: current == ThemeMode.light,
                onSelected: () => ref
                    .read(themeModeProvider.notifier)
                    .setThemeMode(ThemeMode.light),
              ),
              AppFilterChip(
                label: 'Gelap',
                icon: Icons.dark_mode_outlined,
                selected: current == ThemeMode.dark,
                onSelected: () => ref
                    .read(themeModeProvider.notifier)
                    .setThemeMode(ThemeMode.dark),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BiometricLockCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(biometricLockEnabledProvider);
    final primary = AppColors.primaryOf(context);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.borderOf(context)),
        boxShadow: AppSpacing.subtleCardShadow(context),
      ),
      child: SwitchListTile(
        secondary: CircleAvatar(
          backgroundColor: AppColors.softTint(context, primary),
          child: Icon(Icons.fingerprint_rounded, color: primary, size: 20),
        ),
        title: const Text('Kunci Biometrik'),
        subtitle: const Text('Sidik jari / Face ID saat membuka aplikasi'),
        value: enabled,
        onChanged: (val) async {
          final ok =
              await ref.read(biometricLockEnabledProvider.notifier).toggle(val);
          if (!ok && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Kunci biometrik tidak tersedia atau verifikasi dibatalkan.',
                ),
              ),
            );
          }
        },
      ),
    );
  }
}

class _AppUpdateCard extends ConsumerStatefulWidget {
  @override
  ConsumerState<_AppUpdateCard> createState() => _AppUpdateCardState();
}

class _AppUpdateCardState extends ConsumerState<_AppUpdateCard> {
  bool _checking = false;
  String? _versionLabel;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final (ver, build) =
        await ref.read(appUpdateServiceProvider).getInstalledVersion();
    if (!mounted) {
      return;
    }
    setState(() => _versionLabel = 'v$ver (build $build)');
  }

  Future<void> _checkNow() async {
    setState(() => _checking = true);
    final updateService = ref.read(appUpdateServiceProvider);
    final updateInfo = await updateService.checkForUpdate();
    if (!mounted) {
      return;
    }
    setState(() => _checking = false);

    if (updateInfo != null) {
      await AppUpdateDialog.show(
        context,
        versionInfo: updateInfo,
        updateService: updateService,
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          updateService.isAndroidSupported
              ? 'Aplikasi sudah menggunakan versi terbaru (${_versionLabel ?? ''}).'
              : 'Cek update APK hanya tersedia di perangkat Android.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primary = AppColors.primaryOf(context);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.borderOf(context)),
        boxShadow: AppSpacing.subtleCardShadow(context),
      ),
      padding: AppSpacing.cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.softTint(context, primary),
                child: Icon(
                  Icons.system_update_rounded,
                  color: primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pembaruan Aplikasi',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Versi terpasang: ${_versionLabel ?? 'Memuat...'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton.tonalIcon(
            onPressed: _checking ? null : _checkNow,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(_checking ? 'Mengecek Pembaruan...' : 'Cek Update'),
          ),
        ],
      ),
    );
  }
}

class _ResetDataCard extends ConsumerStatefulWidget {
  final int familyId;
  final String familyName;
  final bool isOwner;

  const _ResetDataCard({
    required this.familyId,
    required this.familyName,
    required this.isOwner,
  });

  @override
  ConsumerState<_ResetDataCard> createState() => _ResetDataCardState();
}

class _ResetDataCardState extends ConsumerState<_ResetDataCard> {
  bool _processing = false;

  Future<void> _handleResetPersonal() async {
    final confirmed = await _showResetConfirmDialog(
      title: 'Reset Data Pribadi',
      description:
          'Menghapus seluruh transaksi dan rekening berstatus Pribadi (Private) milik Anda di "${widget.familyName}". Data bersama keluarga tidak akan terpengaruh.',
      includeModeSelector: false,
    );
    if (confirmed == null) return;

    await _executeReset(
      action: () => ref.read(authRepositoryProvider).resetPersonalData(
            familyId: widget.familyId,
            password: confirmed.password,
            confirmation: confirmed.confirmation,
          ),
      successMessage: 'Data keuangan pribadi Anda berhasil direset.',
    );
  }

  Future<void> _handleResetFamily() async {
    final confirmed = await _showResetConfirmDialog(
      title: 'Reset Pembukuan Keluarga',
      description:
          'Menghapus data keuangan keluarga "${widget.familyName}" secara permanen. Tindakan ini tidak dapat dibatalkan.',
      includeModeSelector: true,
    );
    if (confirmed == null) return;

    await _executeReset(
      action: () => ref.read(authRepositoryProvider).resetFamilyData(
            familyId: widget.familyId,
            mode: confirmed.mode,
            password: confirmed.password,
            confirmation: confirmed.confirmation,
          ),
      successMessage: 'Data pembukuan keluarga berhasil direset.',
    );
  }

  Future<void> _executeReset({
    required Future<void> Function() action,
    required String successMessage,
  }) async {
    setState(() => _processing = true);
    try {
      await action();
      await ref.read(syncEngineProvider).bootstrapFullResync(widget.familyId);
      ref.invalidate(dashboardSummaryProvider);
      ref.invalidate(transactionsListProvider);
      ref.invalidate(walletsListProvider);
      ref.invalidate(categoriesListProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(successMessage)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _processing = false);
      }
    }
  }

  Future<({String mode, String password, String confirmation})?>
      _showResetConfirmDialog({
    required String title,
    required String description,
    required bool includeModeSelector,
  }) async {
    final passwordCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String selectedMode = 'transactions_only';

    final result = await showDialog<
        ({String mode, String password, String confirmation})>(
      context: context,
      builder: (ctx) {
        final errorColor = Theme.of(ctx).colorScheme.error;
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final isValid = passwordCtrl.text.isNotEmpty &&
                confirmCtrl.text.trim() == 'RESET';
            return AlertDialog(
              title: Text(title, style: TextStyle(color: errorColor)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(description),
                    if (includeModeSelector) ...[
                      const SizedBox(height: AppSpacing.md),
                      DropdownButtonFormField<String>(
                        initialValue: selectedMode,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Mode Reset',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'transactions_only',
                            child: Text(
                              'Hapus Transaksi & Saldo (Rekening Tetap)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          DropdownMenuItem(
                            value: 'full',
                            child: Text(
                              'Reset Total (Hapus Rekening & Kategori)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => selectedMode = val);
                          }
                        },
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: passwordCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password Akun',
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: confirmCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Ketik RESET untuk konfirmasi',
                        hintText: 'RESET',
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: errorColor),
                  onPressed: isValid
                      ? () => Navigator.of(ctx).pop((
                            mode: selectedMode,
                            password: passwordCtrl.text,
                            confirmation: confirmCtrl.text.trim(),
                          ))
                      : null,
                  child: const Text('Reset Sekarang'),
                ),
              ],
            );
          },
        );
      },
    );

    passwordCtrl.dispose();
    confirmCtrl.dispose();
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: errorColor.withValues(alpha: 0.4)),
        boxShadow: AppSpacing.subtleCardShadow(context),
      ),
      padding: AppSpacing.cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.softTint(context, errorColor),
                child: Icon(
                  Icons.restart_alt_rounded,
                  color: errorColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Mulai Ulang Pembukuan',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Hapus riwayat keuangan untuk memulai catatan dari awal.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: errorColor,
              side: BorderSide(color: errorColor.withValues(alpha: 0.6)),
            ),
            onPressed: _processing ? null : _handleResetPersonal,
            icon: const Icon(Icons.person_off_outlined, size: 18),
            label: Text(
              _processing ? 'Memproses...' : 'Reset Data Pribadi Saya',
            ),
          ),
          if (widget.isOwner) ...[
            const SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: errorColor),
              onPressed: _processing ? null : _handleResetFamily,
              icon: const Icon(Icons.delete_forever_rounded, size: 18),
              label: Text(
                _processing ? 'Memproses...' : 'Reset Pembukuan Keluarga',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RoleBadge extends StatelessWidget {
  final String roleSlug;

  const _RoleBadge({required this.roleSlug});

  @override
  Widget build(BuildContext context) {
    final normalized = roleSlug.toLowerCase();
    final Color color = normalized == 'owner'
        ? AppColors.primaryOf(context)
        : (normalized == 'admin' ? AppColors.secondary : AppColors.warning);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.softTint(context, color),
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Text(
        roleSlug.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _OpenSourceLicensesPage extends StatefulWidget {
  const _OpenSourceLicensesPage();

  @override
  State<_OpenSourceLicensesPage> createState() =>
      _OpenSourceLicensesPageState();
}

class _OpenSourceLicensesPageState extends State<_OpenSourceLicensesPage> {
  final TextEditingController _searchController = TextEditingController();
  late final Future<List<MapEntry<String, List<LicenseEntry>>>> _licensesFuture;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _licensesFuture = _loadLicenses();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<MapEntry<String, List<LicenseEntry>>>> _loadLicenses() async {
    final grouped = <String, List<LicenseEntry>>{};
    await for (final entry in LicenseRegistry.licenses) {
      for (final package in entry.packages) {
        grouped.putIfAbsent(package, () => []).add(entry);
      }
    }
    final sorted = grouped.entries.toList()
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    return sorted;
  }

  _LicenseSummary _summarizeLicense(List<LicenseEntry> entries) {
    final fullText = entries
        .expand((e) => e.paragraphs)
        .map((p) => p.text)
        .join('\n')
        .toLowerCase();

    if (fullText.contains('permission is hereby granted, free of charge')) {
      return const _LicenseSummary(
        label: 'Lisensi MIT',
        shortNote: 'Gratis dipakai dengan mencantumkan pembuat asli',
        plainExplanation:
            'Komponen ini gratis dan boleh digunakan untuk aplikasi pribadi '
            'maupun komersial. Syaratnya hanya tetap mencantumkan nama pembuat '
            'aslinya, dan pembuat komponen tidak memberikan jaminan garansi resmi.',
      );
    }
    if (fullText.contains('redistribution and use in source and binary forms')) {
      return const _LicenseSummary(
        label: 'Lisensi BSD',
        shortNote: 'Gratis dipakai dengan mencantumkan pembuat asli',
        plainExplanation:
            'Komponen ini gratis digunakan dan dibagikan kembali, selama nama '
            'pembuat aslinya tetap dicantumkan dan tidak memakai nama pembuat '
            'untuk promosi tanpa izin tertulis. Pembuat tidak menanggung '
            'garansi resmi.',
      );
    }
    if (fullText.contains('apache license') ||
        fullText.contains('apache.org/licenses/license-2.0')) {
      return const _LicenseSummary(
        label: 'Lisensi Apache 2.0',
        shortNote: 'Gratis dipakai & dimodifikasi secara resmi',
        plainExplanation:
            'Komponen ini gratis digunakan, diubah, dan dibagikan kembali, '
            'termasuk untuk aplikasi komersial. Pembuatnya juga memberikan '
            'izin paten terkait, selama nama pembuat asli dan catatan '
            'perubahan tetap dicantumkan.',
      );
    }
    if (fullText.contains('permission to use, copy, modify, and/or distribute')) {
      return const _LicenseSummary(
        label: 'Lisensi ISC',
        shortNote: 'Gratis dipakai dengan mencantumkan pembuat asli',
        plainExplanation:
            'Komponen ini gratis digunakan untuk keperluan apa pun, selama '
            'pemberitahuan hak cipta aslinya tetap disertakan tanpa jaminan '
            'garansi resmi.',
      );
    }
    if (fullText.contains('mozilla public license')) {
      return const _LicenseSummary(
        label: 'Lisensi Mozilla (MPL 2.0)',
        shortNote: 'Gratis dipakai; ubahan komponen ikut terbuka',
        plainExplanation:
            'Komponen ini gratis dipakai dalam aplikasi. Jika kode komponen '
            'aslinya diubah, perubahan pada file tersebut harus ikut dibagikan '
            'secara terbuka.',
      );
    }
    if (fullText.contains('gnu general public license') ||
        fullText.contains('gnu lesser general public license')) {
      return const _LicenseSummary(
        label: 'Lisensi GPL / LGPL',
        shortNote: 'Berbagi kode terbuka sesuai aturan pembuat',
        plainExplanation:
            'Komponen ini bersifat terbuka (open-source). Penggunaan dan '
            'perubahannya mengikuti aturan berbagi kode terbuka sesuai '
            'ketentuan pembuat aslinya.',
      );
    }
    if (fullText.contains('zlib') ||
        fullText.contains('altered source versions must be plainly marked')) {
      return const _LicenseSummary(
        label: 'Lisensi Zlib',
        shortNote: 'Gratis dipakai dengan catatan hak cipta',
        plainExplanation:
            'Komponen ini bebas digunakan secara gratis untuk keperluan apa '
            'pun, selama tidak mengklaim sebagai buatan sendiri dan tetap '
            'menyertakan catatan hak ciptanya.',
      );
    }
    if (fullText.contains('unicode') && fullText.contains('copyright')) {
      return const _LicenseSummary(
        label: 'Lisensi Unicode',
        shortNote: 'Standar teks gratis dengan hak cipta',
        plainExplanation:
            'Komponen standar teks dan bahasa ini gratis digunakan dan '
            'dibagikan selama pemberitahuan hak cipta aslinya tetap disertakan.',
      );
    }

    return const _LicenseSummary(
      label: 'Lisensi Khusus',
      shortNote: 'Ketentuan khusus dari pembuat komponen',
      plainExplanation:
          'Komponen ini memiliki izin penggunaan khusus dari pembuatnya. '
          'Anda dapat melihat ketentuan lengkapnya pada teks asli di bawah.',
    );
  }

  Widget _buildLicenseBody(
    BuildContext context,
    List<LicenseEntry> entries,
    _LicenseSummary summary,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = AppColors.primaryOf(context);
    final textStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      height: 1.45,
      color: isDark
          ? AppColors.textSecondaryDark
          : AppColors.textSecondaryLight,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: AppColors.softTint(context, primary),
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            border: Border.all(color: primary.withValues(alpha: 0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Ringkasan Mudah Dipahami (${summary.label})',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: primary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                summary.plainExplanation,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(height: 1.45),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
            border: Border.all(color: AppColors.borderOf(context)),
          ),
          child: ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            childrenPadding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.md,
            ),
            title: const Text(
              'Lihat teks lisensi asli (Bahasa Inggris)',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'Ketentuan resmi dari pembuat (${entries.length} dokumen)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0) const Divider(height: 20),
                for (final paragraph in entries[i].paragraphs)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: 8,
                      left: paragraph.indent == LicenseParagraph.centeredIndent
                          ? 0
                          : paragraph.indent * 12.0,
                    ),
                    child: SelectableText(
                      paragraph.text,
                      textAlign:
                          paragraph.indent == LicenseParagraph.centeredIndent
                          ? TextAlign.center
                          : TextAlign.start,
                      style: textStyle,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lisensi & Komponen Aplikasi')),
      body: FutureBuilder<List<MapEntry<String, List<LicenseEntry>>>>(
        future: _licensesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Menyiapkan daftar komponen…'),
                ],
              ),
            );
          }

          if (snapshot.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  'Daftar lisensi tidak dapat dimuat saat ini.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          final allPackages = snapshot.data ?? const [];
          final normalizedQuery = _query.trim().toLowerCase();
          final filtered = normalizedQuery.isEmpty
              ? allPackages
              : allPackages
                    .where((e) => e.key.toLowerCase().contains(normalizedQuery))
                    .toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceOf(context),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(color: AppColors.borderOf(context)),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Apa Itu Halaman Ini?',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'OmahKas dibuat dengan bantuan berbagai komponen '
                            'gratis yang dibagikan secara terbuka oleh para '
                            'pengembang di seluruh dunia.\n\n'
                            'Sebagai bentuk penghargaan, kami mencantumkan izin '
                            'penggunaan (lisensi) dari setiap komponen tersebut. '
                            'Ketuk nama komponen di bawah untuk melihat '
                            'ringkasan yang mudah dipahami beserta teks resminya.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'Cari nama komponen…',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Hapus pencarian',
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                              ),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            'Tidak ada komponen yang cocok dengan pencarian Anda.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.md,
                          0,
                          AppSpacing.md,
                          AppSpacing.lg,
                        ),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final summary = _summarizeLicense(item.value);
                          return Container(
                            decoration: BoxDecoration(
                              color: AppColors.surfaceOf(context),
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusMd,
                              ),
                              border: Border.all(
                                color: AppColors.borderOf(context),
                              ),
                            ),
                            child: ExpansionTile(
                              shape: const Border(),
                              collapsedShape: const Border(),
                              tilePadding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                              ),
                              childrenPadding: const EdgeInsets.fromLTRB(
                                AppSpacing.md,
                                0,
                                AppSpacing.md,
                                AppSpacing.md,
                              ),
                              title: Text(
                                item.key,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${summary.label} • ${summary.shortNote}',
                              ),
                              children: [
                                _buildLicenseBody(context, item.value, summary),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _LicenseSummary {
  const _LicenseSummary({
    required this.label,
    required this.shortNote,
    required this.plainExplanation,
  });

  final String label;
  final String shortNote;
  final String plainExplanation;
}
