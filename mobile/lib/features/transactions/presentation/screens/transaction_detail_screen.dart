import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/money_formatter.dart';
import '../../../../core/utils/thousands_separator_formatter.dart';
import '../../../../shared/widgets/fintech_buttons.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../budgets/presentation/screens/budgets_screen.dart';
import '../../../dashboard/presentation/screens/dashboard_screen.dart';
import '../../../reports/presentation/screens/reports_screen.dart';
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
        title: const Text('Hapus Transaksi?'),
        content: const Text(
          'Transaksi ini akan dihapus dan saldo rekening akan dikembalikan secara otomatis.',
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
            child: const Text('Hapus Transaksi'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await ref
            .read(transactionRepositoryProvider)
            .deleteTransaction(tx.uuid);
        ref.invalidate(transactionsListProvider);
        ref.invalidate(dashboardSummaryProvider);
        ref.invalidate(walletsListProvider);
        ref.invalidate(reportsPayloadProvider);
        ref.invalidate(budgetsListProvider);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Transaksi berhasil dihapus dan saldo rekening telah dikembalikan.',
              ),
              backgroundColor: AppColors.primary,
            ),
          );
          context.pop();
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Gagal menghapus transaksi: $e'),
              backgroundColor: AppColors.expense,
            ),
          );
        }
      }
    }
  }

  Future<void> _showEditDialog(
    BuildContext context,
    WidgetRef ref,
    TransactionEntity tx,
  ) async {
    final amountDigits = tx.amount.split('.').first;
    final amountCtrl = TextEditingController(
      text: ThousandsSeparatorInputFormatter.formatDigits(amountDigits),
    );
    final descCtrl = TextEditingController(text: tx.description ?? '');
    final notesCtrl = TextEditingController(text: tx.notes ?? '');

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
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
                  'Edit Transaksi',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.lg),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [ThousandsSeparatorInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'Nominal (IDR)',
                    prefixText: 'Rp ',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Judul / Deskripsi',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (Opsional)',
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                PrimaryButton(
                  label: 'Simpan Perubahan',
                  icon: Icons.check_circle_outline_rounded,
                  onPressed: () async {
                    final rawDigits =
                        amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
                    if (rawDigits.isEmpty || int.parse(rawDigits) <= 0) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text('Nominal harus lebih besar dari Rp 0.'),
                          backgroundColor: AppColors.expense,
                        ),
                      );
                      return;
                    }
                    try {
                      await ref
                          .read(transactionRepositoryProvider)
                          .updateTransaction(
                            uuid: tx.uuid,
                            walletId: tx.walletId,
                            destinationWalletId: tx.destinationWalletId,
                            categoryId: tx.categoryId,
                            type: tx.type,
                            amountDecimal: '$rawDigits.00',
                            visibility: tx.visibility,
                            description: descCtrl.text.trim(),
                            notes: notesCtrl.text.trim(),
                          );
                      if (ctx.mounted) {
                        Navigator.of(ctx).pop(true);
                      }
                    } catch (e) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text('Gagal menyimpan perubahan: $e'),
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
    );

    if (saved == true) {
      ref.invalidate(transactionDetailProvider(tx.uuid));
      ref.invalidate(transactionsListProvider);
      ref.invalidate(dashboardSummaryProvider);
      ref.invalidate(walletsListProvider);
      ref.invalidate(reportsPayloadProvider);
      ref.invalidate(budgetsListProvider);
    }
  }

  Future<void> _uploadReceipt(
    BuildContext context,
    WidgetRef ref,
    TransactionEntity tx,
  ) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );
    if (picked == null) {
      return;
    }
    try {
      await ref.read(transactionRepositoryProvider).uploadAttachment(
            transactionUuid: tx.uuid,
            filePath: picked.path,
          );
      ref.invalidate(transactionDetailProvider(tx.uuid));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Foto struk berhasil diunggah.'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengunggah struk: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(transactionDetailProvider(transactionUuid));
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail Transaksi'),
        actions: [
          detailAsync.maybeWhen(
            data: (tx) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!kIsWeb)
                  IconButton(
                    tooltip: 'Unggah Struk',
                    icon: const Icon(Icons.receipt_outlined),
                    onPressed: () => _uploadReceipt(context, ref, tx),
                  ),
                IconButton(
                  tooltip: 'Edit Transaksi',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _showEditDialog(context, ref, tx),
                ),
                IconButton(
                  tooltip: 'Hapus Transaksi',
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.expense,
                  ),
                  onPressed: () => _confirmDelete(context, ref, tx),
                ),
              ],
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: detailAsync.when(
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
                        label: 'Tanggal',
                        value: tx.transactionDate.length >= 16
                            ? tx.transactionDate.substring(0, 16).replaceFirst('T', ' ')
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
                'Riwayat Mutasi Saldo',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (tx.walletEntries.isEmpty)
                const Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Text('Mutasi saldo menunggu sinkronisasi server.'),
                  ),
                )
              else
                ...tx.walletEntries.map((entry) {
                  final isCredit = entry['direction'] == 'credit';
                  final entryType = (entry['entry_type'] ?? '').toString();
                  final entryLabel = switch (entryType) {
                    'expense' => 'Pengeluaran',
                    'income' => 'Pemasukan',
                    'transfer_out' => 'Transfer Keluar',
                    'transfer_in' => 'Transfer Masuk',
                    'reversal' => 'Koreksi / Pembatalan Saldo',
                    'adjustment' => 'Penyesuaian Saldo',
                    _ => isCredit ? 'Dana Masuk' : 'Dana Keluar',
                  };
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
                        entryLabel,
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
          ),
        ),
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
