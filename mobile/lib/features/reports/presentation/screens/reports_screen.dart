import 'dart:convert';
import 'dart:io';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/money_formatter.dart';
import '../../../../shared/widgets/fintech_buttons.dart';
import '../../../../shared/widgets/income_expense_card.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

class ReportPeriodNotifier extends Notifier<String> {
  @override
  String build() => 'this_month';

  void setPeriod(String period) => state = period;
}

final reportPeriodProvider = NotifierProvider<ReportPeriodNotifier, String>(
  ReportPeriodNotifier.new,
);

(DateTime start, DateTime end) _resolveLocalReportRange(String period) {
  final now = DateTime.now();
  switch (period) {
    case 'last_month':
      final start = DateTime(now.year, now.month - 1, 1);
      final end = DateTime(now.year, now.month, 0, 23, 59, 59, 999);
      return (start, end);
    case 'this_year':
      final start = DateTime(now.year, 1, 1);
      final end = DateTime(now.year, 12, 31, 23, 59, 59, 999);
      return (start, end);
    case 'this_month':
    default:
      final start = DateTime(now.year, now.month, 1);
      final end = DateTime(now.year, now.month + 1, 0, 23, 59, 59, 999);
      return (start, end);
  }
}

Future<Map<String, dynamic>> _buildLocalReportPayload(
  AppDatabase localDb,
  int familyId,
  String period,
) async {
  final (start, end) = _resolveLocalReportRange(period);
  final allTransactions = await localDb.getTransactionsByFamily(familyId);
  final allCategories = await localDb.getCategoriesByFamily(familyId);

  final categoriesByServerId = <int, Map<String, dynamic>>{};
  for (final cat in allCategories) {
    final serverId = cat['server_id'] as int?;
    if (serverId != null) {
      categoriesByServerId[serverId] = cat;
    }
  }

  var totalIncomeMinor = 0;
  var totalExpenseMinor = 0;
  var transferVolumeMinor = 0;
  final filteredTxs = <Map<String, dynamic>>[];
  final expenseByCategory = <String, Map<String, dynamic>>{};

  for (final tx in allTransactions) {
    final rawDate = tx['transaction_date']?.toString() ?? '';
    final parsed = DateTime.tryParse(rawDate)?.toLocal();
    if (parsed == null || parsed.isBefore(start) || parsed.isAfter(end)) {
      continue;
    }
    filteredTxs.add(tx);

    final type = (tx['type'] ?? '').toString();
    final amountMinor = MoneyFormatter.parseToMinorUnits(
      tx['amount']?.toString(),
    );

    if (type == 'income') {
      totalIncomeMinor += amountMinor;
    } else if (type == 'expense') {
      totalExpenseMinor += amountMinor;

      final catId = tx['category_id'] as int?;
      final matchedCat = catId != null ? categoriesByServerId[catId] : null;
      final catName =
          (tx['category_name'] ?? matchedCat?['name'] ?? 'Tanpa Kategori')
              .toString();
      final catColor =
          (tx['category_color'] ?? matchedCat?['color']) as String?;
      final key = catId != null ? 'id:$catId' : 'name:$catName';

      final bucket = expenseByCategory.putIfAbsent(
        key,
        () => <String, dynamic>{
          'category_id': catId,
          'name': catName,
          'color': catColor,
          'transactions_count': 0,
          'total_minor': 0,
        },
      );
      bucket['transactions_count'] = (bucket['transactions_count'] as int) + 1;
      bucket['total_minor'] = (bucket['total_minor'] as int) + amountMinor;
    } else if (type == 'transfer') {
      transferVolumeMinor += amountMinor;
    }
  }

  final netCashflowMinor = totalIncomeMinor - totalExpenseMinor;
  final savingsRate = (totalIncomeMinor > 0 && netCashflowMinor > 0)
      ? ((netCashflowMinor * 100) / totalIncomeMinor).toStringAsFixed(2)
      : '0.00';

  final sortedCategories = expenseByCategory.values.toList()
    ..sort(
      (a, b) => (b['total_minor'] as int).compareTo(a['total_minor'] as int),
    );

  final categoriesOutput = sortedCategories.map((item) {
    final minor = item['total_minor'] as int;
    final pct = totalExpenseMinor > 0
        ? ((minor * 100) / totalExpenseMinor).toStringAsFixed(2)
        : '0.00';
    return <String, dynamic>{
      'category_id': item['category_id'],
      'name': item['name'],
      'color': item['color'],
      'transactions_count': item['transactions_count'],
      'total_amount': MoneyFormatter.minorUnitsToDecimalString(minor),
      'percentage': pct,
    };
  }).toList();

  return <String, dynamic>{
    'summary': <String, dynamic>{
      'total_income': MoneyFormatter.minorUnitsToDecimalString(totalIncomeMinor),
      'total_expense': MoneyFormatter.minorUnitsToDecimalString(
        totalExpenseMinor,
      ),
      'net_cashflow': MoneyFormatter.minorUnitsToDecimalString(netCashflowMinor),
      'transfer_volume': MoneyFormatter.minorUnitsToDecimalString(
        transferVolumeMinor,
      ),
      'savings_rate_percent': savingsRate,
    },
    'cashflow': <String, dynamic>{},
    'categories': <String, dynamic>{
      'categories': categoriesOutput,
    },
    'members': <String, dynamic>{},
    'transactions': filteredTxs,
  };
}

String _escapeCsvField(Object? value) {
  final text = (value ?? '').toString().replaceAll('"', '""');
  if (text.contains(',') || text.contains('"') || text.contains('\n')) {
    return '"$text"';
  }
  return text;
}

Uint8List _buildLocalCsvBytes(
  Map<String, dynamic> payload,
  String period,
) {
  final summary =
      (payload['summary'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  final categoriesData =
      (payload['categories'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  final categories = (categoriesData['categories'] is List)
      ? (categoriesData['categories'] as List)
          .whereType<Map<String, dynamic>>()
          .toList()
      : const <Map<String, dynamic>>[];
  final transactions = (payload['transactions'] is List)
      ? (payload['transactions'] as List)
          .whereType<Map<String, dynamic>>()
          .toList()
      : const <Map<String, dynamic>>[];

  final periodLabel = switch (period) {
    'last_month' => 'Bulan Lalu',
    'this_year' => 'Tahun Ini',
    _ => 'Bulan Ini',
  };

  final lines = <String>[
    'Laporan Keuangan OmahKas (Offline)',
    'Periode,${_escapeCsvField(periodLabel)}',
    'Total Pemasukan,${_escapeCsvField(summary['total_income'] ?? '0.00')}',
    'Total Pengeluaran,${_escapeCsvField(summary['total_expense'] ?? '0.00')}',
    'Arus Kas Bersih,${_escapeCsvField(summary['net_cashflow'] ?? '0.00')}',
    'Rasio Tabungan (%),${_escapeCsvField(summary['savings_rate_percent'] ?? '0.00')}',
    '',
    'Komposisi Pengeluaran per Kategori',
    'Kategori,Jumlah Transaksi,Total,Persentase (%)',
    ...categories.map(
      (cat) => [
        _escapeCsvField(cat['name']),
        _escapeCsvField(cat['transactions_count']),
        _escapeCsvField(cat['total_amount']),
        _escapeCsvField(cat['percentage']),
      ].join(','),
    ),
    '',
    'Daftar Transaksi',
    'Tanggal,Tipe,Kategori,Dompet,Keterangan,Nominal',
    ...transactions.map(
      (tx) => [
        _escapeCsvField(tx['transaction_date']),
        _escapeCsvField(tx['type']),
        _escapeCsvField(tx['category_name'] ?? '-'),
        _escapeCsvField(tx['wallet_name'] ?? '-'),
        _escapeCsvField(tx['description'] ?? ''),
        _escapeCsvField(tx['amount']),
      ].join(','),
    ),
  ];

  // UTF-8 BOM so Excel displays Indonesian characters cleanly.
  final csvContent = '\uFEFF${lines.join('\r\n')}';
  return Uint8List.fromList(utf8.encode(csvContent));
}

final reportsPayloadProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  ref.watch(offlineBuildProvider);
  final offline = ref.watch(isOfflineBuildProvider);
  final family = ref.watch(authNotifierProvider).activeFamily;
  final period = ref.watch(reportPeriodProvider);
  if (family == null) {
    return <String, dynamic>{};
  }
  if (offline) {
    final localDb = ref.watch(appDatabaseProvider);
    return _buildLocalReportPayload(localDb, family.id, period);
  }
  final api = ref.watch(apiClientProvider);
  final query = {'period': period};
  final summaryResp = await api.get('/reports/summary', queryParameters: query);
  final cashflowResp =
      await api.get('/reports/income-expense', queryParameters: query);
  final categoriesResp =
      await api.get('/reports/categories', queryParameters: query);
  Map<String, dynamic> membersData = <String, dynamic>{};
  try {
    final membersResp =
        await api.get('/reports/members', queryParameters: query);
    membersData = (membersResp['data'] as Map<String, dynamic>?) ??
        <String, dynamic>{};
  } catch (_) {
    membersData = <String, dynamic>{};
  }

  return {
    'summary': summaryResp['data'] ?? <String, dynamic>{},
    'cashflow': cashflowResp['data'] ?? <String, dynamic>{},
    'categories': categoriesResp['data'] ?? <String, dynamic>{},
    'members': membersData,
  };
});

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  static const MethodChannel _platformChannel =
      MethodChannel('id.familyfinance.family_finance/updater');

  Future<void> _exportReport(
    BuildContext context,
    WidgetRef ref, {
    required String format,
    required String period,
  }) async {
    try {
      final isPdf = format == 'pdf';
      final isCsv = format == 'csv';
      late final List<int> bytes;
      if (isCsv) {
        final family = ref.read(authNotifierProvider).activeFamily;
        if (family == null) {
          throw Exception('Ruang keuangan tidak ditemukan.');
        }
        final localDb = ref.read(appDatabaseProvider);
        final payload = await _buildLocalReportPayload(
          localDb,
          family.id,
          period,
        );
        bytes = _buildLocalCsvBytes(payload, period);
      } else {
        final path = isPdf ? '/reports/export/pdf' : '/reports/export/excel';
        bytes = await ref
            .read(apiClientProvider)
            .downloadBytes(path, queryParameters: {'period': period});
      }
      if (bytes.isEmpty) {
        throw Exception('File laporan kosong.');
      }

      final ext = isCsv ? 'csv' : (isPdf ? 'pdf' : 'xlsx');
      final mimeType = isCsv
          ? 'text/csv'
          : (isPdf
              ? 'application/pdf'
              : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
      final fileName =
          'omahkas-laporan-$period-${DateTime.now().millisecondsSinceEpoch}.$ext';

      String savedLocation = '${bytes.length} bytes';
      String? contentUri;

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final saved = await _platformChannel.invokeMapMethod<String, dynamic>(
          'saveToDownloads',
          {
            'fileName': fileName,
            'mimeType': mimeType,
            'bytes': Uint8List.fromList(bytes),
          },
        );
        savedLocation =
            (saved?['displayPath'] as String?) ?? 'Download/OmahKas/$fileName';
        contentUri = saved?['uri'] as String?;
      } else if (!kIsWeb) {
        final dir = await getApplicationDocumentsDirectory();
        final file = File('${dir.path}/$fileName');
        await file.writeAsBytes(bytes, flush: true);
        savedLocation = file.path;
      }

      final formatLabel = isCsv
          ? 'CSV (Excel)'
          : (isPdf ? 'PDF' : 'Excel (.xlsx)');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Laporan $formatLabel tersimpan di $savedLocation',
            ),
            backgroundColor: AppColors.primary,
            duration: const Duration(seconds: 6),
            action: contentUri != null
                ? SnackBarAction(
                    label: 'Buka',
                    textColor: Colors.white,
                    onPressed: () {
                      _platformChannel.invokeMethod('openContentUri', {
                        'uri': contentUri,
                        'mimeType': mimeType,
                      });
                    },
                  )
                : null,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengunduh laporan: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(offlineBuildProvider);
    final offline = ref.watch(isOfflineBuildProvider);
    final reportsAsync = ref.watch(reportsPayloadProvider);
    final activePeriod = ref.watch(reportPeriodProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan & Analitik'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Export Laporan',
            icon: const Icon(Icons.download_rounded),
            onSelected: (format) => _exportReport(
              context,
              ref,
              format: format,
              period: activePeriod,
            ),
            itemBuilder: (_) => offline
                ? const [
                    PopupMenuItem(
                      value: 'csv',
                      child: Text('Export CSV (Excel)'),
                    ),
                  ]
                : const [
                    PopupMenuItem(value: 'pdf', child: Text('Export PDF')),
                    PopupMenuItem(
                      value: 'excel',
                      child: Text('Export Excel (.xlsx)'),
                    ),
                  ],
          ),
          IconButton(
            tooltip: 'Muat Ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.invalidate(reportsPayloadProvider),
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
                        label: 'Bulan Ini',
                        selected: activePeriod == 'this_month',
                        onSelected: () => ref
                            .read(reportPeriodProvider.notifier)
                            .setPeriod('this_month'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppFilterChip(
                        label: 'Bulan Lalu',
                        selected: activePeriod == 'last_month',
                        onSelected: () => ref
                            .read(reportPeriodProvider.notifier)
                            .setPeriod('last_month'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppFilterChip(
                        label: 'Tahun Ini',
                        selected: activePeriod == 'this_year',
                        onSelected: () => ref
                            .read(reportPeriodProvider.notifier)
                            .setPeriod('this_year'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: reportsAsync.when(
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
              Builder(
                builder: (context) {
                  final membersMap =
                      (payload['members'] as Map<String, dynamic>?) ??
                      <String, dynamic>{};
                  final membersRaw = membersMap['members'];
                  final membersList = membersRaw is List
                      ? membersRaw.whereType<Map<String, dynamic>>().toList()
                      : const <Map<String, dynamic>>[];
                  if (membersList.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'Rincian per Anggota Keluarga',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      ...membersList.map((m) {
                        final name =
                            (m['member_name'] ?? m['name'] ?? 'Anggota')
                                .toString();
                        final inc = (m['total_income'] ?? '0.00').toString();
                        final exp = (m['total_expense'] ?? '0.00').toString();
                        return Card(
                          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: ListTile(
                            leading: CircleAvatar(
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
                            title: Text(name),
                            subtitle: Text(
                              'Masuk: ${MoneyFormatter.formatIdr(inc)} • Keluar: ${MoneyFormatter.formatIdr(exp)}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        );
                      }),
                    ],
                  );
                },
              ),
            ],
          );
        },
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
