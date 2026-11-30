import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/network/api_client.dart';
import '../../../transactions/domain/entities/transaction_entity.dart';
import '../../../wallets/domain/entities/wallet_entity.dart';
import '../../../../core/utils/money_formatter.dart';

class DashboardSummaryEntity {
  final String familyName;
  final String currencyCode;
  final String totalBalance;
  final String monthlyIncome;
  final String monthlyExpense;
  final String netCashflow;
  final String savingsRatePercent;
  final bool hasBudget;
  final String budgetedAmount;
  final String budgetSpentAmount;
  final String budgetRemainingAmount;
  final double budgetUtilizationPercent;
  final List<WalletEntity> wallets;
  final List<Map<String, dynamic>> expenseCategories;
  final List<TransactionEntity> recentTransactions;
  final int pendingSyncCount;
  final bool isOnline;

  const DashboardSummaryEntity({
    required this.familyName,
    this.currencyCode = 'IDR',
    this.totalBalance = '0.00',
    this.monthlyIncome = '0.00',
    this.monthlyExpense = '0.00',
    this.netCashflow = '0.00',
    this.savingsRatePercent = '0.00',
    this.hasBudget = false,
    this.budgetedAmount = '0.00',
    this.budgetSpentAmount = '0.00',
    this.budgetRemainingAmount = '0.00',
    this.budgetUtilizationPercent = 0.0,
    this.wallets = const [],
    this.expenseCategories = const [],
    this.recentTransactions = const [],
    this.pendingSyncCount = 0,
    this.isOnline = true,
  });

  factory DashboardSummaryEntity.fromJson(
    Map<String, dynamic> json, {
    int pendingSyncCount = 0,
    bool isOnline = true,
  }) {
    final familyMap =
        (json['family'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final budgetMap =
        (json['budget_progress'] as Map<String, dynamic>?) ??
        <String, dynamic>{};
    final walletsRaw = json['wallets'];
    final categoriesRaw = json['expense_categories'];
    final recentRaw = json['recent_transactions'];

    return DashboardSummaryEntity(
      familyName: (familyMap['name'] as String?) ?? 'Keluarga',
      currencyCode: (familyMap['currency_code'] as String?) ?? 'IDR',
      totalBalance: (json['total_balance'] ?? '0.00').toString(),
      monthlyIncome: (json['income'] ?? '0.00').toString(),
      monthlyExpense: (json['expense'] ?? '0.00').toString(),
      netCashflow: (json['net_cashflow'] ?? '0.00').toString(),
      savingsRatePercent:
          (json['savings_rate_percent'] ?? '0.00').toString(),
      hasBudget: budgetMap['has_budget'] == true,
      budgetedAmount: (budgetMap['budgeted_amount'] ?? '0.00').toString(),
      budgetSpentAmount: (budgetMap['spent_amount'] ?? '0.00').toString(),
      budgetRemainingAmount:
          (budgetMap['remaining_amount'] ?? '0.00').toString(),
      budgetUtilizationPercent: double.tryParse(
            (budgetMap['utilization_percent'] ?? '0').toString(),
          ) ??
          0.0,
      wallets: walletsRaw is List
          ? walletsRaw
              .whereType<Map<String, dynamic>>()
              .map(WalletEntity.fromJson)
              .toList()
          : const [],
      expenseCategories: categoriesRaw is List
          ? categoriesRaw.whereType<Map<String, dynamic>>().toList()
          : const [],
      recentTransactions: recentRaw is List
          ? recentRaw
              .whereType<Map<String, dynamic>>()
              .map(TransactionEntity.fromJson)
              .toList()
          : const [],
      pendingSyncCount: pendingSyncCount,
      isOnline: isOnline,
    );
  }
}

class DashboardRepository {
  final ApiClient apiClient;
  final AppDatabase localDb;
  final bool offlineBuild;

  const DashboardRepository({
    required this.apiClient,
    required this.localDb,
    required this.offlineBuild,
  });

  Future<DashboardSummaryEntity> fetchDashboard(
    int familyId,
    String fallbackFamilyName,
  ) async {
    final pendingCount = await localDb.getPendingOutboxCount(familyId);

    try {
      if (offlineBuild) throw StateError('offline mode');
      final response = await apiClient.get('/dashboard');
      final data = response['data'] as Map<String, dynamic>;

      // Cache recent transactions & wallets into Drift SQLite
      final walletsRaw = data['wallets'];
      if (walletsRaw is List) {
        for (final w in walletsRaw.whereType<Map<String, dynamic>>()) {
          await localDb.upsertWallet({...w, 'family_id': familyId});
        }
      }
      final recentRaw = data['recent_transactions'];
      if (recentRaw is List) {
        for (final tx in recentRaw.whereType<Map<String, dynamic>>()) {
          await localDb.upsertTransaction(tx);
        }
      }

      return DashboardSummaryEntity.fromJson(
        data,
        pendingSyncCount: pendingCount,
        isOnline: true,
      );
    } catch (_) {
      final localWallets = await localDb.getWalletsByFamily(familyId);
      final localTxs = await localDb.getTransactionsByFamily(familyId);
      var income = '0.00';
      var expense = '0.00';
      for (final tx in localTxs) {
        final amount = tx['amount'].toString();
        if (tx['type'] == 'income') {
          income = MoneyFormatter.add(income, amount);
        } else if (tx['type'] == 'expense') {
          expense = MoneyFormatter.add(expense, amount);
        }
      }
      var balance = '0.00';
      for (final wallet in localWallets) {
        if (wallet['is_excluded_from_total'] == 1) continue;
        balance = MoneyFormatter.add(balance, wallet['cached_balance'].toString());
      }
      return DashboardSummaryEntity(
        familyName: fallbackFamilyName,
        totalBalance: balance,
        monthlyIncome: income,
        monthlyExpense: expense,
        netCashflow: MoneyFormatter.subtract(income, expense),
        wallets: localWallets.map(WalletEntity.fromJson).toList(),
        recentTransactions:
            localTxs.take(10).map(TransactionEntity.fromJson).toList(),
        pendingSyncCount: pendingCount,
        isOnline: false,
      );
    }
  }
}

final dashboardRepositoryProvider = Provider<DashboardRepository>((ref) {
  return DashboardRepository(
    apiClient: ref.watch(apiClientProvider),
    localDb: ref.watch(appDatabaseProvider),
    offlineBuild: ref.watch(isOfflineBuildProvider),
  );
});
