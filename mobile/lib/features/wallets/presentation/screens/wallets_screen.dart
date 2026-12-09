import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/money_formatter.dart';
import '../../../../core/utils/thousands_separator_formatter.dart';
import '../../../../shared/widgets/fintech_buttons.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/wallet_card.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../dashboard/presentation/screens/dashboard_screen.dart';
import '../../data/repositories/wallet_repository_impl.dart';
import '../../domain/entities/wallet_entity.dart';

final walletsListProvider =
    FutureProvider.autoDispose<List<WalletEntity>>((ref) async {
  final family = ref.watch(authNotifierProvider).activeFamily;
  if (family == null) {
    return const [];
  }
  return ref
      .watch(walletAndCategoryRepositoryProvider)
      .getWallets(family.id);
});

final categoriesListProvider =
    FutureProvider.autoDispose<List<CategoryEntity>>((ref) async {
  final family = ref.watch(authNotifierProvider).activeFamily;
  if (family == null) {
    return const [];
  }
  return ref
      .watch(walletAndCategoryRepositoryProvider)
      .getCategories(family.id);
});

class WalletsScreen extends ConsumerWidget {
  const WalletsScreen({super.key});

  Future<void> _showCreateWalletDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final isOffline = ref.read(isOfflineBuildProvider);
    final nameCtrl = TextEditingController();
    final institutionCtrl = TextEditingController();
    final initialBalanceCtrl = TextEditingController(text: '0');
    String selectedType = 'bank';
    String selectedVisibility = isOffline ? 'private' : 'shared';

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.only(
                  left: AppSpacing.xl,
                  right: AppSpacing.xl,
                  top: AppSpacing.sm,
                  bottom:
                      MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Tambah Rekening / Dompet',
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                    const SizedBox(height: AppSpacing.lg),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Rekening (Contoh: BCA Keluarga)',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    DropdownButtonFormField<String>(
                      initialValue: selectedType,
                      decoration: const InputDecoration(
                        labelText: 'Tipe Rekening',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'bank',
                          child: Text('Rekening Bank'),
                        ),
                        DropdownMenuItem(value: 'cash', child: Text('Tunai')),
                        DropdownMenuItem(
                          value: 'e-wallet',
                          child: Text('Dompet Digital (E-Wallet)'),
                        ),
                        DropdownMenuItem(
                          value: 'savings',
                          child: Text('Tabungan'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => selectedType = val);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (!isOffline) ...[
                      DropdownButtonFormField<String>(
                        initialValue: selectedVisibility,
                        decoration: const InputDecoration(
                          labelText: 'Visibilitas Rekening',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'shared',
                            child: Text('Bersama Keluarga (Shared)'),
                          ),
                          DropdownMenuItem(
                            value: 'private',
                            child: Text('Pribadi (Private)'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() => selectedVisibility = val);
                          }
                        },
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    TextField(
                      controller: institutionCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Bank / Penyedia (Opsional)',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: initialBalanceCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [
                        ThousandsSeparatorInputFormatter(),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Saldo Awal (IDR)',
                        prefixText: 'Rp ',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    PrimaryButton(
                      label: 'Simpan Rekening',
                      icon: Icons.check_circle_outline_rounded,
                      onPressed: () async {
                        if (nameCtrl.text.trim().isEmpty) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text('Nama rekening wajib diisi.'),
                              backgroundColor: AppColors.expense,
                            ),
                          );
                          return;
                        }
                        final family =
                            ref.read(authNotifierProvider).activeFamily;
                        if (family == null) {
                          return;
                        }
                        try {
                          final rawInitial = initialBalanceCtrl.text
                              .replaceAll(RegExp(r'[^0-9]'), '');
                          final formattedDecimal =
                              '${rawInitial.isEmpty ? '0' : rawInitial}.00';
                          await ref
                              .read(walletAndCategoryRepositoryProvider)
                              .createWallet(
                                familyId: family.id,
                                name: nameCtrl.text.trim(),
                                type: selectedType,
                                visibility: selectedVisibility,
                                initialBalance: formattedDecimal,
                                institutionName: institutionCtrl.text.trim(),
                              );
                          if (ctx.mounted) {
                            Navigator.of(ctx).pop(true);
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                content: Text('Gagal menyimpan rekening: $e'),
                                backgroundColor: AppColors.expense,
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ],
                ),
              ),
              ),
            );
          },
        );
      },
    );

    if (created == true) {
      ref.invalidate(walletsListProvider);
      ref.invalidate(dashboardSummaryProvider);
    }
  }

  Future<void> _showEditWalletDialog(
    BuildContext context,
    WidgetRef ref,
    WalletEntity wallet,
  ) async {
    final isOffline = ref.read(isOfflineBuildProvider);
    final nameCtrl = TextEditingController(text: wallet.name);
    final institutionCtrl =
        TextEditingController(text: wallet.institutionName ?? '');
    String selectedVisibility = isOffline ? 'private' : wallet.visibility;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.xl,
              right: AppSpacing.xl,
              top: AppSpacing.sm,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Edit Rekening / Dompet',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Rekening',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (!isOffline) ...[
                    DropdownButtonFormField<String>(
                      initialValue: selectedVisibility,
                      decoration: const InputDecoration(
                        labelText: 'Visibilitas Rekening',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'shared',
                          child: Text('Bersama Keluarga (Shared)'),
                        ),
                        DropdownMenuItem(
                          value: 'private',
                          child: Text('Pribadi (Private)'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => selectedVisibility = val);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  TextField(
                    controller: institutionCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Bank / Penyedia (Opsional)',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  PrimaryButton(
                    label: 'Simpan Perubahan',
                    icon: Icons.check_circle_outline_rounded,
                    onPressed: () async {
                      if (nameCtrl.text.trim().isEmpty) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('Nama rekening wajib diisi.'),
                            backgroundColor: AppColors.expense,
                          ),
                        );
                        return;
                      }
                      try {
                        await ref.read(walletAndCategoryRepositoryProvider).updateWalletLocal({
                          'uuid': wallet.uuid,
                          'name': nameCtrl.text.trim(),
                          'type': wallet.type,
                          'visibility': selectedVisibility,
                          'institution_name': institutionCtrl.text.trim(),
                          'initial_balance': wallet.initialBalance,
                          'cached_balance': wallet.cachedBalance,
                        });
                        if (ctx.mounted) {
                          Navigator.of(ctx).pop(true);
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text('Gagal memperbarui rekening: $e'),
                              backgroundColor: AppColors.expense,
                            ),
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (saved == true) {
      ref.invalidate(walletsListProvider);
      ref.invalidate(dashboardSummaryProvider);
    }
  }

  Future<void> _confirmDeleteWallet(
    BuildContext context,
    WidgetRef ref,
    WalletEntity wallet,
  ) async {
    final confirmed = await ConfirmationDialog.show(
      context,
      title: 'Hapus / Arsipkan Rekening?',
      message: 'Rekening "${wallet.name}" akan dihapus/diarsipkan.',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (!confirmed) {
      return;
    }
    try {
      await ref.read(walletAndCategoryRepositoryProvider).deleteWallet(wallet.uuid);
      ref.invalidate(walletsListProvider);
      ref.invalidate(dashboardSummaryProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Rekening berhasil dihapus/diarsipkan.'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menghapus rekening: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    }
  }

  Future<void> _showEditCategoryDialog(
    BuildContext context,
    WidgetRef ref,
    CategoryEntity cat,
  ) async {
    final nameCtrl = TextEditingController(text: cat.name);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Kategori'),
        content: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: TextField(
            controller: nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Nama Kategori',
              prefixIcon: Icon(Icons.category_outlined),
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
                final isOffline = await ref.read(offlineBuildProvider.future);
                if (isOffline) {
                  await ref.read(appDatabaseProvider).updateLocalCategoryName(cat.uuid, nameCtrl.text.trim());
                } else {
                  await ref.read(apiClientProvider).put(
                    '/categories/${cat.uuid}',
                    data: {'name': nameCtrl.text.trim()},
                  );
                }
                if (ctx.mounted) {
                  Navigator.of(ctx).pop(true);
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(
                      content: Text('Gagal memperbarui kategori: $e'),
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
      ref.invalidate(categoriesListProvider);
    }
  }

  Future<void> _confirmDeleteCategory(
    BuildContext context,
    WidgetRef ref,
    CategoryEntity cat,
  ) async {
    final confirmed = await ConfirmationDialog.show(
      context,
      title: 'Hapus Kategori?',
      message: 'Kategori "${cat.name}" akan dihapus.',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (!confirmed) {
      return;
    }
    try {
      await ref.read(walletAndCategoryRepositoryProvider).deleteCategory(cat.uuid);
      ref.invalidate(categoriesListProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Kategori berhasil dihapus.'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menghapus kategori: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    }
  }

  Future<void> _showWalletLedgerBottomSheet(
    BuildContext context,
    WidgetRef ref,
    WalletEntity wallet,
  ) async {
    final repo = ref.read(walletAndCategoryRepositoryProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.9,
          builder: (ctx, scrollCtrl) {
            return FutureBuilder<List<dynamic>>(
              future: Future.wait([
                repo.getWalletBalanceSummary(wallet.uuid),
                repo.getWalletEntries(wallet.uuid),
              ]),
              builder: (ctx, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final summary = snapshot.data![0] as Map<String, dynamic>;
                final entries =
                    snapshot.data![1] as List<Map<String, dynamic>>;

                return ListView(
                  controller: scrollCtrl,
                  padding: AppSpacing.screenPadding,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Riwayat Saldo: ${wallet.name}',
                            style: Theme.of(ctx).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit Rekening',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _showEditWalletDialog(context, ref, wallet);
                          },
                        ),
                        IconButton(
                          tooltip: 'Hapus Rekening',
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColors.expense,
                          ),
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            _confirmDeleteWallet(context, ref, wallet);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Ringkasan Saldo Rekening',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Card(
                      child: Padding(
                        padding: AppSpacing.cardPadding,
                        child: Column(
                          children: [
                            _LedgerRow(
                              label: 'Saldo Awal',
                              value: MoneyFormatter.formatIdr(
                                (summary['initial_balance'] ??
                                        wallet.initialBalance)
                                    .toString(),
                              ),
                            ),
                            _LedgerRow(
                              label: 'Total Masuk (+)',
                              value: MoneyFormatter.formatIdr(
                                (summary['total_credit'] ?? '0.00').toString(),
                              ),
                              color: AppColors.income,
                            ),
                            _LedgerRow(
                              label: 'Total Keluar (-)',
                              value: MoneyFormatter.formatIdr(
                                (summary['total_debit'] ?? '0.00').toString(),
                              ),
                              color: AppColors.expense,
                            ),
                            const Divider(),
                            _LedgerRow(
                              label: 'Saldo Saat Ini',
                              value: MoneyFormatter.formatIdr(
                                (summary['calculated_balance'] ??
                                        wallet.cachedBalance)
                                    .toString(),
                              ),
                              isBold: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'Riwayat Mutasi Saldo',
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (entries.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(AppSpacing.lg),
                        child: Text('Belum ada mutasi pada rekening ini.'),
                      )
                    else
                      ...entries.map((entry) {
                        final isCredit = entry['direction'] == 'credit';
                        final entryType =
                            (entry['entry_type'] ?? '').toString();
                        return Card(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: ListTile(
                            leading: Icon(
                              isCredit
                                  ? Icons.add_circle_outline
                                  : Icons.remove_circle_outline,
                              color: isCredit
                                  ? AppColors.income
                                  : AppColors.expense,
                            ),
                            title: Text(
                              (entry['description'] ?? entryType).toString(),
                            ),
                            subtitle: Text(
                              'Saldo Setelah: ${MoneyFormatter.formatIdr((entry['balance_after'] ?? '0.00').toString())} • Tipe: $entryType',
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: Text(
                              '${isCredit ? '+' : '-'}${MoneyFormatter.formatIdr((entry['amount'] ?? '0.00').toString())}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: isCredit
                                    ? AppColors.income
                                    : AppColors.expense,
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                );
              },
            );
          },
          ),
        );
      },
    );
  }

  Future<void> _showCreateCategoryDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final nameCtrl = TextEditingController();
    String selectedType = 'expense';

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.xl,
              right: AppSpacing.xl,
              top: AppSpacing.sm,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xl,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Tambah Kategori Custom',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Kategori (Contoh: Uang Jajan Anak)',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    initialValue: selectedType,
                    decoration: const InputDecoration(
                      labelText: 'Jenis Kategori',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'expense',
                        child: Text('Pengeluaran'),
                      ),
                      DropdownMenuItem(
                        value: 'income',
                        child: Text('Pemasukan'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setModalState(() => selectedType = val);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  PrimaryButton(
                    label: 'Simpan Kategori',
                    icon: Icons.check_circle_outline_rounded,
                    onPressed: () async {
                      final family =
                          ref.read(authNotifierProvider).activeFamily;
                      if (nameCtrl.text.trim().isEmpty || family == null) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('Nama kategori wajib diisi.'),
                            backgroundColor: AppColors.expense,
                          ),
                        );
                        return;
                      }
                      try {
                        await ref
                            .read(walletAndCategoryRepositoryProvider)
                            .createCategory(
                              familyId: family.id,
                              name: nameCtrl.text.trim(),
                              type: selectedType,
                            );
                        if (ctx.mounted) {
                          Navigator.of(ctx).pop(true);
                        }
                      } catch (e) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text('Gagal menyimpan kategori: $e'),
                              backgroundColor: AppColors.expense,
                            ),
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (created == true) {
      ref.invalidate(categoriesListProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletsAsync = ref.watch(walletsListProvider);
    final categoriesAsync = ref.watch(categoriesListProvider);

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Rekening & Kategori'),
          actions: [
            IconButton(
              tooltip: 'Tambah Kategori Custom',
              icon: const Icon(Icons.add_box_outlined),
              onPressed: () => _showCreateCategoryDialog(context, ref),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Rekening & Dompet'),
              Tab(text: 'Kategori'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _showCreateWalletDialog(context, ref),
          icon: const Icon(Icons.add),
          label: const Text('Tambah Rekening'),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: TabBarView(
                children: [
                  walletsAsync.when(
                    loading: () => const Padding(
                      padding: AppSpacing.screenPadding,
                      child: SkeletonLoadingList(),
                    ),
                    error: (err, _) => ErrorStateView(
                      message: err.toString(),
                      onRetry: () => ref.invalidate(walletsListProvider),
                    ),
                    data: (wallets) => wallets.isEmpty
                        ? EmptyStateView(
                            title: 'Belum Ada Rekening',
                            message:
                                'Tambahkan rekening bank, kas tunai, atau e-wallet keluarga Anda.',
                            actionLabel: 'Tambah Rekening',
                            onAction: () =>
                                _showCreateWalletDialog(context, ref),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.lg,
                              AppSpacing.lg,
                              AppSpacing.lg,
                              96,
                            ),
                            itemCount: wallets.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: AppSpacing.sm),
                            itemBuilder: (ctx, i) {
                              final w = wallets[i];
                              return WalletCard(
                                name: w.name,
                                typeLabel: w.typeLabel,
                                balanceDecimal: w.cachedBalance,
                                currencyCode: w.currencyCode,
                                visibility: w.visibility,
                                institutionName: w.institutionName,
                                accountNumber: w.accountNumber,
                                colorHex: w.color,
                                onTap: () => _showWalletLedgerBottomSheet(
                                  context,
                                  ref,
                                  w,
                                ),
                              );
                            },
                          ),
                  ),
                  categoriesAsync.when(
                    loading: () => const Padding(
                      padding: AppSpacing.screenPadding,
                      child: SkeletonLoadingList(),
                    ),
                    error: (err, _) => ErrorStateView(
                      message: err.toString(),
                      onRetry: () => ref.invalidate(categoriesListProvider),
                    ),
                    data: (categories) => _CategoryListTab(
                      categories: categories,
                      onEdit: (cat) =>
                          _showEditCategoryDialog(context, ref, cat),
                      onDelete: (cat) =>
                          _confirmDeleteCategory(context, ref, cat),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryListTab extends StatefulWidget {
  final List<CategoryEntity> categories;
  final void Function(CategoryEntity cat) onEdit;
  final void Function(CategoryEntity cat) onDelete;

  const _CategoryListTab({
    required this.categories,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_CategoryListTab> createState() => _CategoryListTabState();
}

class _CategoryListTabState extends State<_CategoryListTab> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  String _typeFilter = 'all';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = _query.trim().toLowerCase();
    final filtered = widget.categories.where((cat) {
      if (_typeFilter != 'all' && cat.type != _typeFilter) {
        return false;
      }
      if (trimmed.isNotEmpty && !cat.name.toLowerCase().contains(trimmed)) {
        return false;
      }
      return true;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.xs,
          ),
          child: TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: 'Cari kategori...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.xs,
          ),
          child: Row(
            children: [
              AppFilterChip(
                label: 'Semua (${widget.categories.length})',
                selected: _typeFilter == 'all',
                onSelected: () => setState(() => _typeFilter = 'all'),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppFilterChip(
                label: 'Pengeluaran',
                selected: _typeFilter == 'expense',
                onSelected: () => setState(() => _typeFilter = 'expense'),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppFilterChip(
                label: 'Pemasukan',
                selected: _typeFilter == 'income',
                onSelected: () => setState(() => _typeFilter = 'income'),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const EmptyStateView(
                  title: 'Kategori Tidak Ditemukan',
                  message:
                      'Coba ubah kata kunci pencarian atau filter jenis kategori.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    96,
                  ),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (ctx, i) {
                    final cat = filtered[i];
                    final isIncome = cat.type == 'income';
                    final accent =
                        isIncome ? AppColors.income : AppColors.expense;
                    return Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceOf(context),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        border:
                            Border.all(color: AppColors.borderOf(context)),
                        boxShadow: AppSpacing.subtleCardShadow(context),
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppColors.softTint(context, accent),
                          child: Icon(
                            isIncome
                                ? Icons.trending_up_rounded
                                : Icons.shopping_bag_outlined,
                            color: accent,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          cat.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          isIncome
                              ? 'Kategori Pemasukan'
                              : 'Kategori Pengeluaran',
                        ),
                        trailing: cat.isSystem
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.softTint(
                                    context,
                                    AppColors.textSecondaryLight,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusPill,
                                  ),
                                ),
                                child: const Text(
                                  'Sistem',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Edit Kategori',
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () => widget.onEdit(cat),
                                  ),
                                  IconButton(
                                    tooltip: 'Hapus Kategori',
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 18,
                                      color: AppColors.expense,
                                    ),
                                    onPressed: () => widget.onDelete(cat),
                                  ),
                                ],
                              ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _LedgerRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  final bool isBold;

  const _LedgerRow({
    required this.label,
    required this.value,
    this.color,
    this.isBold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
