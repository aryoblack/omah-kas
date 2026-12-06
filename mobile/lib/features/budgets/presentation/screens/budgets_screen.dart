import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/money_formatter.dart';
import '../../../../core/utils/thousands_separator_formatter.dart';
import '../../../../shared/widgets/budget_progress_card.dart';
import '../../../../shared/widgets/fintech_buttons.dart';
import '../../../../shared/widgets/searchable_select_field.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../dashboard/presentation/screens/dashboard_screen.dart';
import '../../../wallets/presentation/screens/wallets_screen.dart';

final budgetsListProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  ref.watch(offlineBuildProvider);
  final family = ref.watch(authNotifierProvider).activeFamily;
  if (family == null) {
    return const [];
  }
  final now = DateTime.now();
  if (ref.watch(isOfflineBuildProvider)) {
    final db = ref.watch(appDatabaseProvider);
    final list = await db.getBudgetsByFamily(
      family.id,
      periodYear: now.year,
      periodMonth: now.month,
    );
    final enriched = <Map<String, dynamic>>[];
    for (final budget in list) {
      final progress = await db.getBudgetProgressOffline(family.id, budget);
      enriched.add({
        ...budget,
        'progress': progress,
      });
    }
    return enriched;
  }
  final api = ref.watch(apiClientProvider);
  final resp = await api.get(
    '/budgets',
    queryParameters: {
      'period_year': now.year,
      'period_month': now.month,
    },
  );
  final raw = resp['data'];
  final list = raw is List
      ? raw.whereType<Map<String, dynamic>>().toList()
      : (raw is Map && raw['data'] is List)
          ? (raw['data'] as List).whereType<Map<String, dynamic>>().toList()
          : const <Map<String, dynamic>>[];

  final enriched = <Map<String, dynamic>>[];
  for (final budget in list) {
    final id = (budget['uuid'] ?? budget['id'] ?? '').toString();
    if (id.isEmpty) {
      enriched.add(budget);
      continue;
    }
    try {
      final progResp = await api.get('/budgets/$id/progress');
      final progData = progResp['data'];
      if (progData is Map<String, dynamic>) {
        enriched.add({
          ...budget,
          'progress': progData,
        });
      } else {
        enriched.add(budget);
      }
    } catch (_) {
      enriched.add(budget);
    }
  }
  return enriched;
});

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  String _formatMinorUnitsToDecimal(int minorUnits) {
    final isNeg = minorUnits < 0;
    final absVal = minorUnits.abs();
    final whole = absVal ~/ 100;
    final frac = (absVal % 100).toString().padLeft(2, '0');
    return '${isNeg ? '-' : ''}$whole.$frac';
  }

  Future<void> _copyPreviousMonth(BuildContext context, WidgetRef ref) async {
    final now = DateTime.now();
    try {
      if (ref.read(isOfflineBuildProvider)) {
        final familyId = ref.read(authNotifierProvider).activeFamily?.id ?? 1;
        final db = ref.read(appDatabaseProvider);
        final prevMonth = now.month == 1 ? 12 : now.month - 1;
        final prevYear = now.month == 1 ? now.year - 1 : now.year;
        final prevBudgets = await db.getBudgetsByFamily(
          familyId,
          periodYear: prevYear,
          periodMonth: prevMonth,
        );
        if (prevBudgets.isEmpty) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Tidak ada anggaran bulan lalu untuk disalin.'),
                backgroundColor: AppColors.expense,
              ),
            );
          }
          return;
        }
        for (final prev in prevBudgets) {
          final localId = await db.nextOfflineId();
          await db.upsertBudget({
            'uuid': 'offline-budget-$localId',
            'id': localId,
            'family_id': familyId,
            'name': 'Anggaran ${now.month}/${now.year}',
            'period_year': now.year,
            'period_month': now.month,
            'total_amount': prev['total_amount'] ?? '0.00',
            'notes': prev['notes'],
            'details': prev['details'] ?? const [],
            'sync_status': 'local',
          });
        }
      } else {
        await ref.read(apiClientProvider).post(
          '/budgets/copy-previous',
          data: {
            'target_year': now.year,
            'target_month': now.month,
          },
        );
      }
      ref.invalidate(budgetsListProvider);
      ref.invalidate(dashboardSummaryProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Anggaran bulan lalu berhasil disalin.'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyalin anggaran: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    }
  }

  Future<void> _showBudgetFormModal(
    BuildContext context,
    WidgetRef ref, {
    Map<String, dynamic>? existingBudget,
    int? editCategoryId,
    String? editAmountDecimal,
  }) async {
    List<dynamic> categories;
    try {
      categories = await ref.read(categoriesListProvider.future);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal memuat kategori: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
      return;
    }

    final expenseCategories =
        categories.where((c) => c.type == 'expense').toList();
    if (!context.mounted) {
      return;
    }
    if (expenseCategories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Belum ada kategori pengeluaran. Tambah kategori dulu.'),
          backgroundColor: AppColors.expense,
        ),
      );
      return;
    }

    final existingList = ref.read(budgetsListProvider).value ?? const [];
    final targetBudget =
        existingBudget ?? (existingList.isNotEmpty ? existingList.first : null);

    final rawInit = (editAmountDecimal ?? '').split('.').first;
    final amountCtrl = TextEditingController(
      text: rawInit.isEmpty
          ? ''
          : ThousandsSeparatorInputFormatter.formatDigits(rawInit),
    );
    int? selectedCategoryId =
        editCategoryId ?? (expenseCategories.first.id as int);
    final now = DateTime.now();
    bool isSubmitting = false;
    String? errorMsg;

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
                    editCategoryId != null
                        ? 'Edit Batas Anggaran Kategori'
                        : (targetBudget != null
                            ? 'Tambah Kategori ke Anggaran ${now.month}/${now.year}'
                            : 'Buat Anggaran Bulan ${now.month}/${now.year}'),
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (errorMsg != null) ...[
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.softTint(ctx, AppColors.expense),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      ),
                      child: Text(
                        errorMsg!,
                        style: const TextStyle(
                          color: AppColors.expense,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  SearchableSelectField<int>(
                    value: selectedCategoryId,
                    labelText: 'Kategori Pengeluaran',
                    searchHint: 'Cari kategori...',
                    prefixIcon: Icons.category_outlined,
                    options: expenseCategories
                        .map(
                          (c) => SearchableSelectOption<int>(
                            value: c.id as int,
                            label: c.name.toString(),
                          ),
                        )
                        .toList(),
                    onChanged: (val) =>
                        setModalState(() => selectedCategoryId = val),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: const [
                      ThousandsSeparatorInputFormatter(),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Batas Anggaran (IDR)',
                      prefixText: 'Rp ',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  PrimaryButton(
                    label: 'Simpan Anggaran',
                    icon: Icons.check_circle_outline_rounded,
                    isLoading: isSubmitting,
                    onPressed: isSubmitting
                        ? null
                        : () async {
                            final raw = amountCtrl.text
                                .replaceAll(RegExp(r'[^0-9]'), '');
                            final parsedAmount = int.tryParse(raw) ?? 0;
                            if (selectedCategoryId == null) {
                              setModalState(
                                () => errorMsg = 'Silakan pilih kategori.',
                              );
                              return;
                            }
                            if (parsedAmount <= 0) {
                              setModalState(
                                () => errorMsg =
                                    'Batas anggaran harus lebih besar dari Rp 0.',
                              );
                              return;
                            }

                            setModalState(() {
                              isSubmitting = true;
                              errorMsg = null;
                            });

                            try {
                              final newAmountDecimal = '$parsedAmount.00';

                              if (targetBudget != null) {
                                final budgetId = (targetBudget['uuid'] ??
                                        targetBudget['id'] ??
                                        '')
                                    .toString();
                                final existingDetails =
                                    (targetBudget['details'] is List)
                                        ? (targetBudget['details'] as List)
                                            .whereType<Map<String, dynamic>>()
                                            .toList()
                                        : const <Map<String, dynamic>>[];

                                final mergedByCat =
                                    <int, Map<String, dynamic>>{};
                                for (final d in existingDetails) {
                                  final cid =
                                      (d['category_id'] as num?)?.toInt();
                                  if (cid != null) {
                                    mergedByCat[cid] = {
                                      'category_id': cid,
                                      'amount': (d['amount'] ?? '0.00')
                                          .toString(),
                                      'alert_threshold_percent':
                                          (d['alert_threshold_percent'] as num?)
                                                  ?.toInt() ??
                                              80,
                                    };
                                  }
                                }
                                mergedByCat[selectedCategoryId!] = {
                                  'category_id': selectedCategoryId,
                                  'amount': newAmountDecimal,
                                  'alert_threshold_percent': 80,
                                };

                                int totalMinor = 0;
                                for (final item in mergedByCat.values) {
                                  totalMinor += MoneyFormatter.parseToMinorUnits(
                                    item['amount'].toString(),
                                  );
                                }

                                if (ref.read(isOfflineBuildProvider)) {
                                  final familyId = ref
                                          .read(authNotifierProvider)
                                          .activeFamily
                                          ?.id ??
                                      1;
                                  final db = ref.read(appDatabaseProvider);
                                  await db.upsertBudget({
                                    'uuid': budgetId,
                                    'id': targetBudget['id'],
                                    'family_id': familyId,
                                    'name': (targetBudget['name'] ??
                                            'Anggaran ${now.month}/${now.year}')
                                        .toString(),
                                    'period_year': targetBudget['period_year'] ??
                                        now.year,
                                    'period_month':
                                        targetBudget['period_month'] ??
                                            now.month,
                                    'total_amount':
                                        _formatMinorUnitsToDecimal(totalMinor),
                                    'details': mergedByCat.values.toList(),
                                    'sync_status': 'local',
                                  });
                                } else {
                                  await ref.read(apiClientProvider).put(
                                    '/budgets/$budgetId',
                                    data: {
                                      'name': (targetBudget['name'] ??
                                              'Anggaran ${now.month}/${now.year}')
                                          .toString(),
                                      'total_amount':
                                          _formatMinorUnitsToDecimal(totalMinor),
                                      'details': mergedByCat.values.toList(),
                                    },
                                  );
                                }
                              } else {
                                if (ref.read(isOfflineBuildProvider)) {
                                  final familyId = ref
                                          .read(authNotifierProvider)
                                          .activeFamily
                                          ?.id ??
                                      1;
                                  final db = ref.read(appDatabaseProvider);
                                  final localId = await db.nextOfflineId();
                                  await db.upsertBudget({
                                    'uuid': 'offline-budget-$localId',
                                    'id': localId,
                                    'family_id': familyId,
                                    'period_year': now.year,
                                    'period_month': now.month,
                                    'name': 'Anggaran ${now.month}/${now.year}',
                                    'total_amount': newAmountDecimal,
                                    'details': [
                                      {
                                        'category_id': selectedCategoryId,
                                        'amount': newAmountDecimal,
                                        'alert_threshold_percent': 80,
                                      },
                                    ],
                                    'sync_status': 'local',
                                  });
                                } else {
                                  await ref.read(apiClientProvider).post(
                                    '/budgets',
                                    data: {
                                      'period_year': now.year,
                                      'period_month': now.month,
                                      'name': 'Anggaran ${now.month}/${now.year}',
                                      'total_amount': newAmountDecimal,
                                      'details': [
                                        {
                                          'category_id': selectedCategoryId,
                                          'amount': newAmountDecimal,
                                          'alert_threshold_percent': 80,
                                        },
                                      ],
                                    },
                                  );
                                }
                              }

                              if (ctx.mounted) {
                                Navigator.of(ctx).pop(true);
                              }
                            } catch (e) {
                              setModalState(() {
                                isSubmitting = false;
                                errorMsg = e.toString();
                              });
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
      ref.invalidate(budgetsListProvider);
      ref.invalidate(dashboardSummaryProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Anggaran berhasil disimpan.'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    }
  }

  Future<void> _deleteBudgetCategory(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> budget,
    int categoryId,
    String categoryName,
  ) async {
    final budgetId = (budget['uuid'] ?? budget['id'] ?? '').toString();
    final budgetName = (budget['name'] ?? 'Anggaran Bulanan').toString();
    final existingDetails = (budget['details'] is List)
        ? (budget['details'] as List)
            .whereType<Map<String, dynamic>>()
            .toList()
        : const <Map<String, dynamic>>[];

    final remainingDetails = existingDetails
        .where((d) => (d['category_id'] as num?)?.toInt() != categoryId)
        .map(
          (d) => {
            'category_id': (d['category_id'] as num?)?.toInt(),
            'amount': (d['amount'] ?? '0.00').toString(),
            'alert_threshold_percent':
                (d['alert_threshold_percent'] as num?)?.toInt() ?? 80,
          },
        )
        .where((d) => d['category_id'] != null)
        .toList();

    final confirmed = await ConfirmationDialog.show(
      context,
      title: 'Hapus Kategori dari Anggaran?',
      message: remainingDetails.isEmpty
          ? 'Kategori "$categoryName" adalah satu-satunya kategori. Menghapusnya akan menghapus "$budgetName".'
          : 'Kategori "$categoryName" akan dihapus dari "$budgetName".',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (!confirmed) {
      return;
    }

    try {
      if (ref.read(isOfflineBuildProvider)) {
        final db = ref.read(appDatabaseProvider);
        if (remainingDetails.isEmpty) {
          await db.deleteLocalBudget(budgetId);
        } else {
          int totalMinor = 0;
          for (final item in remainingDetails) {
            totalMinor += MoneyFormatter.parseToMinorUnits(
              item['amount'].toString(),
            );
          }
          await db.upsertBudget({
            ...budget,
            'uuid': budgetId,
            'name': budgetName,
            'total_amount': _formatMinorUnitsToDecimal(totalMinor),
            'details': remainingDetails,
            'sync_status': 'local',
          });
        }
      } else if (remainingDetails.isEmpty) {
        await ref.read(apiClientProvider).delete('/budgets/$budgetId');
      } else {
        int totalMinor = 0;
        for (final item in remainingDetails) {
          totalMinor += MoneyFormatter.parseToMinorUnits(
            item['amount'].toString(),
          );
        }
        await ref.read(apiClientProvider).put(
          '/budgets/$budgetId',
          data: {
            'name': budgetName,
            'total_amount': _formatMinorUnitsToDecimal(totalMinor),
            'details': remainingDetails,
          },
        );
      }
      ref.invalidate(budgetsListProvider);
      ref.invalidate(dashboardSummaryProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Kategori anggaran berhasil dihapus.'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menghapus kategori anggaran: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    }
  }

  Future<void> _deleteBudget(
    BuildContext context,
    WidgetRef ref,
    String budgetId,
    String budgetName,
  ) async {
    final confirmed = await ConfirmationDialog.show(
      context,
      title: 'Hapus Anggaran?',
      message: 'Anggaran "$budgetName" akan dihapus.',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (!confirmed) {
      return;
    }
    try {
      if (ref.read(isOfflineBuildProvider)) {
        await ref.read(appDatabaseProvider).deleteLocalBudget(budgetId);
      } else {
        await ref.read(apiClientProvider).delete('/budgets/$budgetId');
      }
      ref.invalidate(budgetsListProvider);
      ref.invalidate(dashboardSummaryProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Anggaran berhasil dihapus.'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menghapus anggaran: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final budgetsAsync = ref.watch(budgetsListProvider);
    final family = ref.watch(authNotifierProvider).activeFamily;
    final currency = family?.currencyCode ?? 'IDR';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Anggaran Bulanan'),
        actions: [
          IconButton(
            tooltip: 'Salin dari Bulan Lalu',
            icon: const Icon(Icons.copy_all_rounded),
            onPressed: () => _copyPreviousMonth(context, ref),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showBudgetFormModal(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah Anggaran'),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(budgetsListProvider);
                await ref.read(budgetsListProvider.future);
              },
              child: budgetsAsync.when(
                loading: () => const Padding(
                  padding: AppSpacing.screenPadding,
                  child: LoadingSkeleton(itemCount: 4),
                ),
                error: (err, _) => ErrorStateView(
                  message: err.toString(),
                  onRetry: () => ref.invalidate(budgetsListProvider),
                ),
                data: (budgets) {
                  if (budgets.isEmpty) {
                    return EmptyState(
                      title: 'Belum Ada Anggaran Bulan Ini',
                      message:
                          'Buat anggaran per kategori untuk mengontrol pengeluaran keluarga atau salin dari bulan lalu.',
                      icon: Icons.pie_chart_outline_rounded,
                      actionLabel: 'Buat Anggaran',
                      onAction: () => _showBudgetFormModal(context, ref),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.lg,
                      AppSpacing.lg,
                      96,
                    ),
                    itemCount: budgets.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSpacing.md),
                    itemBuilder: (ctx, i) {
                      final b = budgets[i];
                      final progress =
                          b['progress'] as Map<String, dynamic>?;

                      final categoryItems = (progress?['categories'] is List)
                          ? (progress!['categories'] as List)
                              .whereType<Map<String, dynamic>>()
                              .toList()
                          : (b['details'] is List)
                              ? (b['details'] as List)
                                  .whereType<Map<String, dynamic>>()
                                  .toList()
                              : const <Map<String, dynamic>>[];

                      final hasCategories = categoryItems.isNotEmpty;
                      final allocated = (hasCategories
                              ? (progress?['allocated_categories_amount'] ??
                                  progress?['total_budgeted_amount'] ??
                                  b['total_amount'] ??
                                  '0.00')
                              : (progress?['total_budgeted_amount'] ??
                                  b['total_amount'] ??
                                  '0.00'))
                          .toString();
                      final spent = (hasCategories
                              ? (progress?['budgeted_categories_spent'] ??
                                  '0.00')
                              : (progress?['total_actual_spent'] ?? '0.00'))
                          .toString();
                      final remainingMinor =
                          MoneyFormatter.parseToMinorUnits(allocated) -
                              MoneyFormatter.parseToMinorUnits(spent);
                      final remaining =
                          _formatMinorUnitsToDecimal(remainingMinor);
                      final allocatedMinor =
                          MoneyFormatter.parseToMinorUnits(allocated);
                      final spentMinor =
                          MoneyFormatter.parseToMinorUnits(spent);
                      final util = allocatedMinor > 0
                          ? (spentMinor * 100.0) / allocatedMinor
                          : 0.0;

                      final unbudgetedSpent =
                          (progress?['unbudgeted_categories_spent'] ?? '0.00')
                              .toString();
                      final unbudgetedMinor =
                          MoneyFormatter.parseToMinorUnits(unbudgetedSpent);

                      final budgetId = (b['uuid'] ?? b['id'] ?? '').toString();
                      final budgetName =
                          (b['name'] ?? 'Anggaran Bulanan').toString();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  budgetName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Hapus Anggaran',
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 20,
                                  color: AppColors.expense,
                                ),
                                onPressed: () => _deleteBudget(
                                  context,
                                  ref,
                                  budgetId,
                                  budgetName,
                                ),
                              ),
                            ],
                          ),
                          BudgetProgressCard(
                            budgetedDecimal: allocated,
                            spentDecimal: spent,
                            remainingDecimal: remaining,
                            utilizationPercent: util,
                            currencyCode: currency,
                          ),
                          if (categoryItems.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.sm),
                            ...categoryItems.map((item) {
                              final catId =
                                  (item['category_id'] as num?)?.toInt();
                              final catName = (item['category_name'] ??
                                      (item['category'] as Map?)?['name'] ??
                                      'Kategori')
                                  .toString();
                              final itemSpent =
                                  (item['actual_spent'] ?? '0.00').toString();
                              final itemLimit = (item['budgeted_amount'] ??
                                      item['amount'] ??
                                      '0.00')
                                  .toString();
                              final itemSpentMinor =
                                  MoneyFormatter.parseToMinorUnits(itemSpent);
                              final itemLimitMinor =
                                  MoneyFormatter.parseToMinorUnits(itemLimit);
                              final itemRatio = itemLimitMinor > 0
                                  ? (itemSpentMinor / itemLimitMinor)
                                      .clamp(0.0, 1.0)
                                  : 0.0;
                              final isOver = itemSpentMinor > itemLimitMinor;
                              return Container(
                                margin: const EdgeInsets.only(
                                  bottom: AppSpacing.xs,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceOf(context),
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.radiusSm,
                                  ),
                                  border: Border.all(
                                    color: AppColors.borderOf(context),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    AppSpacing.md,
                                    AppSpacing.sm,
                                    AppSpacing.xs,
                                    AppSpacing.sm,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  catName,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .titleSmall,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  'Terpakai ${MoneyFormatter.formatIdr(itemSpent, currencyCode: currency)} / ${MoneyFormatter.formatIdr(itemLimit, currencyCode: currency)}',
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall,
                                                ),
                                              ],
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Edit Batas Kategori',
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                              size: 18,
                                            ),
                                            onPressed: () =>
                                                _showBudgetFormModal(
                                              context,
                                              ref,
                                              existingBudget: b,
                                              editCategoryId: catId,
                                              editAmountDecimal: itemLimit,
                                            ),
                                          ),
                                          if (catId != null)
                                            IconButton(
                                              tooltip: 'Hapus Kategori',
                                              icon: const Icon(
                                                Icons.delete_outline_rounded,
                                                size: 18,
                                                color: AppColors.expense,
                                              ),
                                              onPressed: () =>
                                                  _deleteBudgetCategory(
                                                context,
                                                ref,
                                                b,
                                                catId,
                                                catName,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: LinearProgressIndicator(
                                          value: itemRatio,
                                          minHeight: 5,
                                          backgroundColor:
                                              AppColors.borderOf(context),
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                            isOver
                                                ? AppColors.expense
                                                : AppColors.primaryOf(context),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ],
                          if (unbudgetedMinor > 0) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(
                                color: AppColors.softTint(
                                  context,
                                  AppColors.warning,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusSm,
                                ),
                                border: Border.all(
                                  color:
                                      AppColors.warning.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.info_outline_rounded,
                                    color: AppColors.warning,
                                    size: 20,
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Pengeluaran di Luar Anggaran: ${MoneyFormatter.formatIdr(unbudgetedSpent, currencyCode: currency)}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Berasal dari transaksi bulan ini pada kategori yang belum dimasukkan ke anggaran.',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
