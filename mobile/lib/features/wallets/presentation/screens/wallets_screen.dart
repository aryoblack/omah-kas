import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/money_formatter.dart';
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
    final nameCtrl = TextEditingController();
    final institutionCtrl = TextEditingController();
    final initialBalanceCtrl = TextEditingController(text: '0');
    String selectedType = 'bank';
    String selectedVisibility = 'shared';

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: AppSpacing.xl,
                right: AppSpacing.xl,
                top: AppSpacing.xl,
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
                      decoration: const InputDecoration(
                        labelText: 'Saldo Awal (IDR)',
                        prefixText: 'Rp ',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    ElevatedButton(
                      onPressed: () async {
                        if (nameCtrl.text.trim().isEmpty) {
                          return;
                        }
                        final family =
                            ref.read(authNotifierProvider).activeFamily;
                        if (family == null) {
                          return;
                        }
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
                      },
                      child: const Text('Simpan Rekening'),
                    ),
                  ],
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

  Future<void> _showWalletLedgerBottomSheet(
    BuildContext context,
    WidgetRef ref,
    WalletEntity wallet,
  ) async {
    final repo = ref.read(walletAndCategoryRepositoryProvider);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return DraggableScrollableSheet(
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
                    Text(
                      'Buku Besar: ${wallet.name}',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Rumus Ledger: Saldo Awal + Total Credit - Total Debit',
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
                              label: 'Total Credit (+)',
                              value: MoneyFormatter.formatIdr(
                                (summary['total_credit'] ?? '0.00').toString(),
                              ),
                              color: AppColors.income,
                            ),
                            _LedgerRow(
                              label: 'Total Debit (-)',
                              value: MoneyFormatter.formatIdr(
                                (summary['total_debit'] ?? '0.00').toString(),
                              ),
                              color: AppColors.expense,
                            ),
                            const Divider(),
                            _LedgerRow(
                              label: 'Saldo Terhitung (Reconciled)',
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
                      'Riwayat Mutasi Ledger (wallet_entries)',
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
        );
      },
    );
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
        body: TabBarView(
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
                      onAction: () => _showCreateWalletDialog(context, ref),
                    )
                  : ListView.separated(
                      padding: AppSpacing.screenPadding,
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
                          colorHex: w.color,
                          onTap: () =>
                              _showWalletLedgerBottomSheet(context, ref, w),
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
              data: (categories) => ListView.separated(
                padding: AppSpacing.screenPadding,
                itemCount: categories.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.xs),
                itemBuilder: (ctx, i) {
                  final cat = categories[i];
                  final isIncome = cat.type == 'income';
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: isIncome
                            ? AppColors.incomeSoft
                            : AppColors.expenseSoft,
                        child: Icon(
                          isIncome
                              ? Icons.trending_up_rounded
                              : Icons.shopping_bag_outlined,
                          color: isIncome
                              ? AppColors.income
                              : AppColors.expense,
                          size: 20,
                        ),
                      ),
                      title: Text(cat.name),
                      subtitle: Text(
                        isIncome
                            ? 'Kategori Pemasukan'
                            : 'Kategori Pengeluaran',
                      ),
                      trailing: cat.isSystem
                          ? const Chip(
                              label: Text(
                                'Sistem',
                                style: TextStyle(fontSize: 11),
                              ),
                            )
                          : null,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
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
