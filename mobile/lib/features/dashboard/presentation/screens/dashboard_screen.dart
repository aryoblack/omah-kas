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
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/transaction_tile.dart';
import '../../../../shared/widgets/wallet_card.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/network/api_client.dart';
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
    ref.watch(offlineBuildProvider);
    final summaryAsync = ref.watch(dashboardSummaryProvider);
    final offline = ref.watch(isOfflineBuildProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppSpacing.lg,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                'assets/images/logo.png',
                width: 28,
                height: 28,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: AppSpacing.sm + 2),
            const Flexible(
              child: Text(
                'OmahKas',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          if (!offline) summaryAsync.maybeWhen(
            data: (summary) => Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xs),
              child: SyncStatusBadge(
                pendingCount: summary.pendingSyncCount,
                isOnline: summary.isOnline,
                onTap: () => context.push('/sync-center'),
              ),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
          if (!offline) IconButton(
            tooltip: 'Anggaran Bulanan',
            icon: const Icon(Icons.pie_chart_outline_rounded, size: 22),
            onPressed: () => context.push('/budgets'),
          ),
          if (!offline) IconButton(
            tooltip: 'Notifikasi & Perencanaan',
            icon: const Icon(Icons.notifications_outlined, size: 22),
            onPressed: () => context.push('/planning'),
          ),
          IconButton(
            tooltip: 'Keamanan & Profil Keluarga',
            icon: const Icon(Icons.shield_outlined, size: 21),
            onPressed: () => context.go('/family'),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(dashboardSummaryProvider);
            await ref.read(dashboardSummaryProvider.future);
          },
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: summaryAsync.when(
                loading: () => const Padding(
                  padding: AppSpacing.screenPadding,
                  child: LoadingSkeleton(itemCount: 5),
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
                    Row(
                      children: [
                        Expanded(
                          child: _QuickActionTile(
                            label: 'Catat',
                            icon: Icons.add_rounded,
                            onTap: () => context.go('/add-transaction'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _QuickActionTile(
                            label: 'Rekening',
                            icon: Icons.account_balance_wallet_outlined,
                            onTap: () => context.push('/wallets'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _QuickActionTile(
                            label: 'Anggaran',
                            icon: Icons.pie_chart_outline_rounded,
                            onTap: () => context.push('/budgets'),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: _QuickActionTile(
                            label: 'Rencana',
                            icon: Icons.savings_outlined,
                            onTap: () => context.push('/planning'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    IncomeExpenseCard(
                      incomeDecimal: summary.monthlyIncome,
                      expenseDecimal: summary.monthlyExpense,
                      currencyCode: summary.currencyCode,
                    ),
                    if (summary.hasBudget) ...[
                      const SizedBox(height: AppSpacing.lg),
                      BudgetProgressCard(
                        budgetedDecimal: summary.budgetedAmount,
                        spentDecimal: summary.budgetSpentAmount,
                        remainingDecimal: summary.budgetRemainingAmount,
                        utilizationPercent: summary.budgetUtilizationPercent,
                        currencyCode: summary.currencyCode,
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    SectionHeader(
                      title: 'Rekening & Dompet',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () => context.push('/wallets'),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text('Kelola'),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          FilledButton.tonalIcon(
                            onPressed: () => context.push('/wallets'),
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Tambah'),
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (summary.wallets.isEmpty)
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border:
                              Border.all(color: AppColors.borderOf(context)),
                        ),
                        child: EmptyState(
                          title: 'Belum Ada Rekening',
                          message:
                              'Tambahkan Kas Tunai, BCA, Mandiri, DANA, atau GoPay untuk mulai mencatat.',
                          icon: Icons.account_balance_wallet_outlined,
                          actionLabel: 'Tambah Rekening',
                          onAction: () => context.push('/wallets'),
                        ),
                      )
                    else
                      SizedBox(
                        height: 158,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: summary.wallets.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: AppSpacing.md),
                          itemBuilder: (context, index) {
                            final wallet = summary.wallets[index];
                            return WalletCard(
                              name: wallet.name,
                              typeLabel: wallet.typeLabel,
                              balanceDecimal: wallet.cachedBalance,
                              currencyCode: wallet.currencyCode,
                              visibility: wallet.visibility,
                              institutionName: wallet.institutionName,
                              accountNumber: wallet.accountNumber,
                              colorHex: wallet.color,
                              compact: true,
                              onTap: () => context.push('/wallets'),
                            );
                          },
                        ),
                      ),
                    if (summary.expenseCategories.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xl),
                      const SectionHeader(title: 'Rincian Pengeluaran Terbesar'),
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border:
                              Border.all(color: AppColors.borderOf(context)),
                          boxShadow: AppSpacing.subtleCardShadow(context),
                        ),
                        padding: AppSpacing.cardPadding,
                        child: Column(
                          children:
                              summary.expenseCategories.take(4).map((cat) {
                            final pct = double.tryParse(
                                  (cat['percentage'] ?? '0').toString(),
                                ) ??
                                0.0;
                            return Padding(
                              padding:
                                  const EdgeInsets.only(bottom: AppSpacing.sm),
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
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyLarge,
                                    ),
                                  ),
                                  Text(
                                    '${pct.toStringAsFixed(1)}%',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  CurrencyText(
                                    amountDecimal:
                                        (cat['total_amount'] ?? '0.00')
                                            .toString(),
                                    currencyCode: summary.currencyCode,
                                    style: theme.textTheme.labelLarge,
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    SectionHeader(
                      title: 'Transaksi Terbaru',
                      actionLabel: 'Lihat Semua',
                      onAction: () => context.go('/transactions'),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    if (summary.recentTransactions.isEmpty)
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border:
                              Border.all(color: AppColors.borderOf(context)),
                        ),
                        child: EmptyState(
                          title: 'Belum Ada Transaksi',
                          message:
                              'Catat pemasukan atau pengeluaran keluarga pertama Anda.',
                          icon: Icons.receipt_long_outlined,
                          actionLabel: 'Tambah Transaksi',
                          onAction: () => context.go('/add-transaction'),
                        ),
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surfaceOf(context),
                          borderRadius: BorderRadius.circular(22),
                          border:
                              Border.all(color: AppColors.borderOf(context)),
                          boxShadow: AppSpacing.subtleCardShadow(context),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(22),
                          child: Column(
                            children: [
                              for (int idx = 0;
                                  idx < summary.recentTransactions.length;
                                  idx++) ...[
                                if (idx > 0)
                                  Divider(
                                    height: 1,
                                    indent: 72,
                                    endIndent: AppSpacing.lg,
                                    color: AppColors.borderOf(context),
                                  ),
                                TransactionItem(
                                  title: summary
                                      .recentTransactions[idx].displayTitle,
                                  subtitle: summary
                                      .recentTransactions[idx].displaySubtitle,
                                  amountDecimal:
                                      summary.recentTransactions[idx].amount,
                                  type: summary.recentTransactions[idx].type,
                                  visibility: summary
                                      .recentTransactions[idx].visibility,
                                  currencyCode: summary.currencyCode,
                                  categoryName: summary
                                      .recentTransactions[idx].categoryName,
                                  syncStatus: summary
                                      .recentTransactions[idx].syncStatus,
                                  borderless: true,
                                  onTap: () => context.push(
                                    '/transactions/${summary.recentTransactions[idx].uuid}',
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: AppSpacing.lg),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = AppColors.primaryOf(context);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderOf(context)),
        boxShadow: AppSpacing.subtleCardShadow(context),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.softTint(context, primary),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: primary, size: 20),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
