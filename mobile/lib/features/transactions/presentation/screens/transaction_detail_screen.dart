import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/money_formatter.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../dashboard/presentation/screens/dashboard_screen.dart';
import '../../../wallets/presentation/screens/wallets_screen.dart';
import '../../data/repositories/transaction_repository_impl.dart';
import '../../domain/entities/transaction_entity.dart';
import 'transaction_list_screen.dart';

final transactionDetailProvider =
    FutureProvider.autoDispose.family<TransactionEntity, String>(
  (ref, uuid) async {
    return ref.watch(transactionRepositoryProvider).getTransactionDetail(uuid);
  },
);

class TransactionDetailScreen extends ConsumerWidget {
  final String transactionUuid;

  const TransactionDetailScreen({
    super.key,
    required this.transactionUuid,
  });

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    TransactionEntity tx,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Transaksi & Buat Reversal?'),
        content: const Text(
          'Menghapus transaksi ini akan membuat entri pembalik (Reversal Entry) pada buku besar dan memulihkan saldo rekening secara otomatis.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.expense,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus & Buat Reversal'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref
          .read(transactionRepositoryProvider)
          .deleteTransaction(tx.uuid);
      ref.invalidate(transactionsListProvider);
      ref.invalidate(dashboardSummaryProvider);
      ref.invalidate(walletsListProvider);
      if (context.mounted) {
        context.pop();
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(transactionDetailProvider(transactionUuid));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail Transaksi & Ledger'),
        actions: [
          detailAsync.maybeWhen(
            data: (tx) => IconButton(
              tooltip: 'Hapus Transaksi',
              icon: const Icon(Icons.delete_outline_rounded,
                  color: AppColors.expense),
              onPressed: () => _confirmDelete(context, ref, tx),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: detailAsync.when(
        loading: () => const Padding(
          padding: AppSpacing.screenPadding,
          child: SkeletonLoadingList(itemCount: 3),
        ),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () =>
              ref.invalidate(transactionDetailProvider(transactionUuid)),
        ),
        data: (tx) {
          final isIncome = tx.type == 'income';
          final isTransfer = tx.type == 'transfer';
          final accent = isIncome
              ? AppColors.income
              : (isTransfer ? AppColors.transfer : AppColors.expense);

          return ListView(
            padding: AppSpacing.screenPadding,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    children: [
                      Chip(
                        label: Text(
                          tx.type.toUpperCase(),
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        backgroundColor: accent.withValues(alpha: 0.12),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        MoneyFormatter.formatIdr(tx.amount),
                        style: theme.textTheme.displaySmall?.copyWith(
                          color: accent,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        tx.displayTitle,
                        style: theme.textTheme.titleMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      const Divider(),
                      _DetailInfoRow(
                        label: 'UUID Transaksi',
                        value: tx.uuid,
                      ),
                      _DetailInfoRow(
                        label: 'Tanggal',
                        value: tx.transactionDate.length >= 16
                            ? tx.transactionDate.substring(0, 16)
                            : tx.transactionDate,
                      ),
                      _DetailInfoRow(
                        label: 'Visibilitas',
                        value: tx.visibility == 'private'
                            ? 'Pribadi (Private)'
                            : 'Bersama Keluarga (Shared)',
                      ),
                      _DetailInfoRow(
                        label: 'Rekening',
                        value: isTransfer
                            ? '${tx.walletName ?? '-'} → ${tx.destinationWalletName ?? '-'}'
                            : (tx.walletName ?? '-'),
                      ),
                      if (!isTransfer)
                        _DetailInfoRow(
                          label: 'Kategori',
                          value: tx.categoryName ?? '-',
                        ),
                      _DetailInfoRow(
                        label: 'Revisi Server',
                        value: 'v${tx.revision}',
                      ),
                      if (tx.notes != null && tx.notes!.isNotEmpty)
                        _DetailInfoRow(
                          label: 'Catatan',
                          value: tx.notes!,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Text(
                'Jejak Buku Besar (Immutable wallet_entries)',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (tx.walletEntries.isEmpty)
                const Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Text('Entri ledger menunggu sinkronisasi server.'),
                  ),
                )
              else
                ...tx.walletEntries.map((entry) {
                  final isCredit = entry['direction'] == 'credit';
                  final entryType = (entry['entry_type'] ?? '').toString();
                  return Card(
                    margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: ListTile(
                      leading: Icon(
                        isCredit
                            ? Icons.arrow_downward_rounded
                            : Icons.arrow_upward_rounded,
                        color: isCredit ? AppColors.income : AppColors.expense,
                      ),
                      title: Text(
                        '${entry['direction'].toString().toUpperCase()} • $entryType',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        'Saldo: ${MoneyFormatter.formatIdr((entry['balance_before'] ?? '0.00').toString())} → ${MoneyFormatter.formatIdr((entry['balance_after'] ?? '0.00').toString())}',
                      ),
                      trailing: Text(
                        MoneyFormatter.formatIdr(
                          (entry['amount'] ?? '0.00').toString(),
                        ),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color:
                              isCredit ? AppColors.income : AppColors.expense,
                        ),
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}

class _DetailInfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _DetailInfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(width: AppSpacing.md),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
        ],
      ),
    );
  }
}
