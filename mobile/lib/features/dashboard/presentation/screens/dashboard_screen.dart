import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/update/app_update_dialog.dart';
import '../../../../core/update/app_update_service.dart';
import '../../../../core/utils/money_formatter.dart';
import '../../../../shared/widgets/balance_card.dart';
import '../../../../shared/widgets/budget_progress_card.dart';
import '../../../../shared/widgets/income_expense_card.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/transaction_tile.dart';
import '../../../../shared/widgets/wallet_card.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/repositories/dashboard_repository_impl.dart';

final dashboardSummaryProvider =
    FutureProvider.autoDispose<DashboardSummaryEntity>((ref) async {
  final authState = ref.watch(authNotifierProvider);
  final activeFamily = authState.activeFamily;
  if (activeFamily == null) {
    return const DashboardSummaryEntity(familyName: 'Keluarga');
  }
  final repo = ref.watch(dashboardRepositoryProvider);
  return repo.fetchDashboard(activeFamily.id, activeFamily.name);
});

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  static bool _checkedUpdateThisSession = false;

  @override
  void initState() {
    super.initState();
    if (!_checkedUpdateThisSession) {
      _checkedUpdateThisSession = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkAppUpdate());
    }
  }

  Future<void> _checkAppUpdate() async {
    final updateService = ref.read(appUpdateServiceProvider);
    final updateInfo = await updateService.checkForUpdate();
    if (!mounted || updateInfo == null) {
      return;
    }
    await AppUpdateDialog.show(
      context,
      versionInfo: updateInfo,
      updateService: updateService,
    );
  }

  @override
  Widget build(BuildContext context) {
    final summaryAsync = ref.watch(dashboardSummaryProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Family Finance'),
        actions: [
          summaryAsync.maybeWhen(
            data: (summary) => Padding(
              padding: const EdgeInsets.only(right: AppSpacing.md),
              child: SyncStatusIndicator(
                pendingCount: summary.pendingSyncCount,
                isOnline: summary.isOnline,
                onTap: () => context.push('/sync-center'),
              ),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
          IconButton(
            tooltip: 'Perencanaan & Notifikasi',
            icon: const Icon(Icons.savings_outlined),
            onPressed: () => context.push('/planning'),
          ),
          IconButton(
            tooltip: 'Rekening & Dompet',
            icon: const Icon(Icons.account_balance_wallet_outlined),
            onPressed: () => context.push('/wallets'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(dashboardSummaryProvider);
          await ref.read(dashboardSummaryProvider.future);
        },
        child: summaryAsync.when(
          loading: () => const Padding(
            padding: AppSpacing.screenPadding,
            child: SkeletonLoadingList(itemCount: 5),
          ),
          error: (err, _) => ErrorStateView(
            message: err.toString(),
            onRetry: () => ref.invalidate(dashboardSummaryProvider),
          ),
          data: (summary) => ListView(
            padding: AppSpacing.screenPadding,
            children: [
              BalanceCard(
                familyName: summary.familyName,
                totalBalanceDecimal: summary.totalBalance,
                currencyCode: summary.currencyCode,
                subtitle:
                    'Arus Kas Bersih Bulan Ini: ${MoneyFormatter.formatIdr(summary.netCashflow, currencyCode: summary.currencyCode, showSign: true)}',
                onFamilyTap: () => context.go('/family'),
              ),
              const SizedBox(height: AppSpacing.lg),
              IncomeExpenseCard(
                incomeDecimal: summary.monthlyIncome,
                expenseDecimal: summary.monthlyExpense,
                currencyCode: summary.currencyCode,
              ),
              const SizedBox(height: AppSpacing.lg),
              if (summary.hasBudget) ...[
                BudgetProgressCard(
                  budgetedDecimal: summary.budgetedAmount,
                  spentDecimal: summary.budgetSpentAmount,
                  remainingDecimal: summary.budgetRemainingAmount,
                  utilizationPercent: summary.budgetUtilizationPercent,
                  currencyCode: summary.currencyCode,
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Rekening & Dompet',
                    style: theme.textTheme.titleMedium,
                  ),
                  TextButton.icon(
                    onPressed: () => context.push('/wallets'),
                    icon: const Icon(Icons.chevron_right_rounded, size: 18),
                    label: const Text('Kelola'),
                  ),
                ],
              ),
              if (summary.wallets.isEmpty)
                Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Belum ada rekening. Tambahkan rekening untuk mulai mencatat.',
                          ),
                        ),
                        TextButton(
                          onPressed: () => context.push('/wallets'),
                          child: const Text('Tambah'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...summary.wallets.take(3).map(
                      (wallet) => Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: WalletCard(
                          name: wallet.name,
                          typeLabel: wallet.typeLabel,
                          balanceDecimal: wallet.cachedBalance,
                          currencyCode: wallet.currencyCode,
                          visibility: wallet.visibility,
                          institutionName: wallet.institutionName,
                          colorHex: wallet.color,
                          onTap: () => context.push('/wallets'),
                        ),
                      ),
                    ),
              if (summary.expenseCategories.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Rincian Pengeluaran Terbesar',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Column(
                      children: summary.expenseCategories.take(4).map((cat) {
                        final pct = double.tryParse(
                              (cat['percentage'] ?? '0').toString(),
                            ) ??
                            0.0;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: AppColors.parseHex(
                                    cat['color'] as String?,
                                    fallback: AppColors.expense,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  (cat['name'] ?? 'Kategori').toString(),
                                  style: theme.textTheme.bodyLarge,
                                ),
                              ),
                              Text(
                                '${pct.toStringAsFixed(1)}%',
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Text(
                                MoneyFormatter.formatIdr(
                                  (cat['total_amount'] ?? '0.00').toString(),
                                  currencyCode: summary.currencyCode,
                                ),
                                style: theme.textTheme.labelLarge,
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Transaksi Terbaru',
                    style: theme.textTheme.titleMedium,
                  ),
                  TextButton(
                    onPressed: () => context.go('/transactions'),
                    child: const Text('Lihat Semua'),
                  ),
                ],
              ),
              if (summary.recentTransactions.isEmpty)
                EmptyStateView(
                  title: 'Belum Ada Transaksi',
                  message:
                      'Catat pemasukan atau pengeluaran keluarga pertama Anda.',
                  icon: Icons.receipt_long_outlined,
                  actionLabel: 'Tambah Transaksi',
                  onAction: () => context.go('/add-transaction'),
                )
              else
                ...summary.recentTransactions.map(
                  (tx) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: TransactionTile(
                      title: tx.displayTitle,
                      subtitle: tx.displaySubtitle,
                      amountDecimal: tx.amount,
                      type: tx.type,
                      visibility: tx.visibility,
                      currencyCode: summary.currencyCode,
                      syncStatus: tx.syncStatus,
                      onTap: () => context.push('/transactions/${tx.uuid}'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
