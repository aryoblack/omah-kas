import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/fintech_buttons.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/transaction_tile.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/repositories/transaction_repository_impl.dart';
import '../../domain/entities/transaction_entity.dart';

class TransactionTypeFilterNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setFilter(String? value) => state = value;
}

final transactionTypeFilterProvider =
    NotifierProvider<TransactionTypeFilterNotifier, String?>(
  TransactionTypeFilterNotifier.new,
);

final transactionsListProvider =
    FutureProvider.autoDispose<List<TransactionEntity>>((ref) async {
  final family = ref.watch(authNotifierProvider).activeFamily;
  final typeFilter = ref.watch(transactionTypeFilterProvider);
  if (family == null) {
    return const [];
  }
  return ref.watch(transactionRepositoryProvider).getTransactions(
        familyId: family.id,
        type: typeFilter,
      );
});

class TransactionListScreen extends ConsumerWidget {
  const TransactionListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeFilter = ref.watch(transactionTypeFilterProvider);
    final txAsync = ref.watch(transactionsListProvider);
    final family = ref.watch(authNotifierProvider).activeFamily;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Transaksi'),
        actions: [
          IconButton(
            tooltip: 'Muat Ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.invalidate(transactionsListProvider),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      AppFilterChip(
                        label: 'Semua',
                        selected: activeFilter == null,
                        onSelected: () => ref
                            .read(transactionTypeFilterProvider.notifier)
                            .setFilter(null),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppFilterChip(
                        label: 'Pemasukan',
                        icon: Icons.south_west_rounded,
                        selected: activeFilter == 'income',
                        onSelected: () => ref
                            .read(transactionTypeFilterProvider.notifier)
                            .setFilter('income'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppFilterChip(
                        label: 'Pengeluaran',
                        icon: Icons.north_east_rounded,
                        selected: activeFilter == 'expense',
                        onSelected: () => ref
                            .read(transactionTypeFilterProvider.notifier)
                            .setFilter('expense'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppFilterChip(
                        label: 'Transfer',
                        icon: Icons.swap_horiz_rounded,
                        selected: activeFilter == 'transfer',
                        onSelected: () => ref
                            .read(transactionTypeFilterProvider.notifier)
                            .setFilter('transfer'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async {
                      ref.invalidate(transactionsListProvider);
                      await ref.read(transactionsListProvider.future);
                    },
                    child: txAsync.when(
                      loading: () => const Padding(
                        padding: AppSpacing.screenPadding,
                        child: LoadingSkeleton(itemCount: 6),
                      ),
                      error: (err, _) => ErrorStateView(
                        message: err.toString(),
                        onRetry: () => ref.invalidate(transactionsListProvider),
                      ),
                      data: (items) => items.isEmpty
                          ? EmptyState(
                              title: 'Tidak Ada Transaksi',
                              message:
                                  'Belum ada transaksi pada filter ini. Ketuk tombol Tambah untuk mencatat.',
                              icon: Icons.receipt_long_outlined,
                              actionLabel: 'Tambah Transaksi',
                              onAction: () => context.go('/add-transaction'),
                            )
                          : ListView.separated(
                              padding: AppSpacing.screenPadding,
                              itemCount: items.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (ctx, i) {
                                final tx = items[i];
                                return TransactionItem(
                                  title: tx.displayTitle,
                                  subtitle: tx.displaySubtitle,
                                  amountDecimal: tx.amount,
                                  type: tx.type,
                                  visibility: tx.visibility,
                                  currencyCode:
                                      family?.currencyCode ?? 'IDR',
                                  categoryName: tx.categoryName,
                                  syncStatus: tx.syncStatus,
                                  onTap: () =>
                                      context.push('/transactions/${tx.uuid}'),
                                );
                              },
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
