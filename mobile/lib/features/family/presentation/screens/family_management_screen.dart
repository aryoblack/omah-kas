import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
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
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                SectionHeader(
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
                if (user != null)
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
                SectionHeader(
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
                membersAsync.when(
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
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                const SectionHeader(title: 'Aplikasi & Pembaruan'),
                const SizedBox(height: AppSpacing.sm),
                _AppUpdateCard(),
              ],
            ),
          ),
        ),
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
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.softTint(context, primary),
          child: Icon(Icons.system_update_rounded, color: primary, size: 20),
        ),
        title: const Text('Pembaruan Aplikasi'),
        subtitle: Text('Versi terpasang: ${_versionLabel ?? 'Memuat...'}'),
        trailing: FilledButton.tonal(
          onPressed: _checking ? null : _checkNow,
          child: Text(_checking ? 'Mengecek...' : 'Cek Update'),
        ),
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
