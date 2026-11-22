import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/money_formatter.dart';
import '../../../../shared/widgets/income_expense_card.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

final reportsPayloadProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final family = ref.watch(authNotifierProvider).activeFamily;
  if (family == null) {
    return <String, dynamic>{};
  }
  final api = ref.watch(apiClientProvider);
  final summaryResp = await api.get('/reports/summary');
  final cashflowResp = await api.get('/reports/income-expense');
  final categoriesResp = await api.get('/reports/categories');

  return {
    'summary': summaryResp['data'] ?? <String, dynamic>{},
    'cashflow': cashflowResp['data'] ?? <String, dynamic>{},
    'categories': categoriesResp['data'] ?? <String, dynamic>{},
  };
});

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reportsAsync = ref.watch(reportsPayloadProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan & Analitik'),
        actions: [
          IconButton(
            tooltip: 'Muat Ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.invalidate(reportsPayloadProvider),
          ),
        ],
      ),
      body: reportsAsync.when(
        loading: () => const Padding(
          padding: AppSpacing.screenPadding,
          child: SkeletonLoadingList(itemCount: 4),
        ),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(reportsPayloadProvider),
        ),
        data: (payload) {
          final summary =
              (payload['summary'] as Map<String, dynamic>?) ??
              <String, dynamic>{};
          final categoriesData =
              (payload['categories'] as Map<String, dynamic>?) ??
              <String, dynamic>{};
          final categoriesList = (categoriesData['categories'] is List)
              ? (categoriesData['categories'] as List)
                  .whereType<Map<String, dynamic>>()
                  .toList()
              : const <Map<String, dynamic>>[];

          final totalIncome =
              (summary['total_income'] ?? '0.00').toString();
          final totalExpense =
              (summary['total_expense'] ?? '0.00').toString();
          final netCashflow =
              (summary['net_cashflow'] ?? '0.00').toString();
          final savingsRate =
              (summary['savings_rate_percent'] ?? '0.00').toString();

          final incomeMinor =
              MoneyFormatter.parseToMinorUnits(totalIncome).toDouble();
          final expenseMinor =
              MoneyFormatter.parseToMinorUnits(totalExpense).toDouble();

          return ListView(
            padding: AppSpacing.screenPadding,
            children: [
              IncomeExpenseCard(
                incomeDecimal: totalIncome,
                expenseDecimal: totalExpense,
              ),
              const SizedBox(height: AppSpacing.md),
              Card(
                child: Padding(
                  padding: AppSpacing.cardPadding,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Arus Kas Bersih',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            MoneyFormatter.formatIdr(
                              netCashflow,
                              showSign: true,
                            ),
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            'Rasio Tabungan',
                            style: theme.textTheme.bodySmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$savingsRate%',
                            style: theme.textTheme.titleLarge,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Grafik Pemasukan vs Pengeluaran',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: SizedBox(
                    height: 190,
                    child: BarChart(
                      BarChartData(
                        alignment: BarChartAlignment.spaceAround,
                        borderData: FlBorderData(show: false),
                        gridData: const FlGridData(show: false),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          leftTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (val, _) {
                                return Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    val.toInt() == 0
                                        ? 'Pemasukan'
                                        : 'Pengeluaran',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        barGroups: [
                          BarChartGroupData(
                            x: 0,
                            barRods: [
                              BarChartRodData(
                                toY: incomeMinor <= 0 ? 1 : incomeMinor,
                                color: AppColors.income,
                                width: 36,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ],
                          ),
                          BarChartGroupData(
                            x: 1,
                            barRods: [
                              BarChartRodData(
                                toY: expenseMinor <= 0 ? 1 : expenseMinor,
                                color: AppColors.expense,
                                width: 36,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Komposisi Pengeluaran per Kategori',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (categoriesList.isEmpty)
                const Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Text(
                      'Belum ada data pengeluaran pada periode ini.',
                    ),
                  ),
                )
              else
                ...categoriesList.map((cat) {
                  return Card(
                    margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.parseHex(
                          cat['color'] as String?,
                          fallback: AppColors.expense,
                        ).withValues(alpha: 0.15),
                        child: Icon(
                          Icons.pie_chart_outline_rounded,
                          color: AppColors.parseHex(
                            cat['color'] as String?,
                            fallback: AppColors.expense,
                          ),
                          size: 20,
                        ),
                      ),
                      title: Text((cat['name'] ?? 'Kategori').toString()),
                      subtitle: Text(
                        '${cat['transactions_count'] ?? 0} transaksi • ${cat['percentage'] ?? '0.00'}%',
                      ),
                      trailing: Text(
                        MoneyFormatter.formatIdr(
                          (cat['total_amount'] ?? '0.00').toString(),
                        ),
                        style: theme.textTheme.titleMedium,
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
