import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  final family = ref.watch(authNotifierProvider).activeFamily;
  if (family == null) {
    return const [];
  }
  final now = DateTime.now();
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
      await ref.read(apiClientProvider).post(
        '/budgets/copy-previous',
        data: {
          'target_year': now.year,
          'target_month': now.month,
        },
      );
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
      await ref.read(apiClientProvider).delete('/budgets/$budgetId');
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

                      final allocated = (progress?['total_budgeted_amount'] ??
                              b['total_amount'] ??
                              '0.00')
                          .toString();
                      final spent =
                          (progress?['total_actual_spent'] ?? '0.00')
                              .toString();
                      final remaining =
                          (progress?['total_remaining_amount'] ?? allocated)
                              .toString();
                      final util = double.tryParse(
                            (progress?['overall_utilization_percent'] ?? '0')
                                .toString(),
                          ) ??
                          0.0;

                      final categoryItems = (progress?['categories'] is List)
                          ? (progress!['categories'] as List)
                              .whereType<Map<String, dynamic>>()
                              .toList()
                          : (b['details'] is List)
                              ? (b['details'] as List)
                                  .whereType<Map<String, dynamic>>()
                                  .toList()
                              : const <Map<String, dynamic>>[];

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
                                child: ListTile(
                                  dense: true,
                                  title: Text(catName),
                                  subtitle: Text(
                                    'Terpakai ${MoneyFormatter.formatIdr(itemSpent, currencyCode: currency)} / ${MoneyFormatter.formatIdr(itemLimit, currencyCode: currency)}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  trailing: IconButton(
                                    tooltip: 'Edit Batas Kategori',
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () => _showBudgetFormModal(
                                      context,
                                      ref,
                                      existingBudget: b,
                                      editCategoryId: catId,
                                      editAmountDecimal: itemLimit,
                                    ),
                                  ),
                                ),
                              );
                            }),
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
