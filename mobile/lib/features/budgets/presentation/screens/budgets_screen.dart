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
  final resp = await ref.watch(apiClientProvider).get(
    '/budgets',
    queryParameters: {
      'year': now.year,
      'month': now.month,
    },
  );
  final raw = resp['data'];
  if (raw is List) {
    return raw.whereType<Map<String, dynamic>>().toList();
  }
  return const [];
});

class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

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
            content: Text(e.toString()),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    }
  }

  Future<void> _showCreateBudgetModal(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final categories = await ref.read(categoriesListProvider.future);
    final expenseCategories =
        categories.where((c) => c.type == 'expense').toList();
    if (!context.mounted) {
      return;
    }

    final amountCtrl = TextEditingController();
    int? selectedCategoryId =
        expenseCategories.isNotEmpty ? expenseCategories.first.id : null;
    final now = DateTime.now();

    final created = await showModalBottomSheet<bool>(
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
                    'Buat Anggaran Bulan ${now.month}/${now.year}',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  SearchableSelectField<int>(
                    value: selectedCategoryId,
                    labelText: 'Kategori Pengeluaran',
                    searchHint: 'Cari kategori...',
                    prefixIcon: Icons.category_outlined,
                    options: expenseCategories
                        .map(
                          (c) => SearchableSelectOption<int>(
                            value: c.id,
                            label: c.name,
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
                    onPressed: () async {
                      final raw =
                          amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
                      if (selectedCategoryId == null ||
                          raw.isEmpty ||
                          int.parse(raw) <= 0) {
                        return;
                      }
                      await ref.read(apiClientProvider).post(
                        '/budgets',
                        data: {
                          'period_year': now.year,
                          'period_month': now.month,
                          'name': 'Anggaran ${now.month}/${now.year}',
                          'items': [
                            {
                              'category_id': selectedCategoryId,
                              'allocated_amount': '$raw.00',
                              'alert_threshold_percent': 80,
                            },
                          ],
                        },
                      );
                      if (ctx.mounted) {
                        Navigator.of(ctx).pop(true);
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

    if (created == true) {
      ref.invalidate(budgetsListProvider);
      ref.invalidate(dashboardSummaryProvider);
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
        onPressed: () => _showCreateBudgetModal(context, ref),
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
                      onAction: () => _showCreateBudgetModal(context, ref),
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
                      final allocated =
                          (b['total_allocated_amount'] ?? b['budgeted_amount'] ?? '0.00')
                              .toString();
                      final spent =
                          (b['total_spent_amount'] ?? b['spent_amount'] ?? '0.00')
                              .toString();
                      final remaining =
                          (b['total_remaining_amount'] ?? b['remaining_amount'] ?? '0.00')
                              .toString();
                      final util = double.tryParse(
                            (b['utilization_percent'] ?? '0').toString(),
                          ) ??
                          0.0;
                      final items = (b['items'] is List)
                          ? (b['items'] as List)
                              .whereType<Map<String, dynamic>>()
                              .toList()
                          : const <Map<String, dynamic>>[];

                      final budgetId = (b['uuid'] ?? b['id'] ?? '').toString();
                      final budgetName = (b['name'] ?? 'Anggaran Bulanan').toString();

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
                                onPressed: () async {
                                  final confirmed =
                                      await ConfirmationDialog.show(
                                    context,
                                    title: 'Hapus Anggaran?',
                                    message:
                                        'Anggaran "$budgetName" akan dihapus.',
                                    confirmLabel: 'Hapus',
                                    cancelLabel: 'Batal',
                                    isDestructive: true,
                                  );
                                  if (!confirmed) {
                                    return;
                                  }
                                  await ref
                                      .read(apiClientProvider)
                                      .delete('/budgets/$budgetId');
                                  ref.invalidate(budgetsListProvider);
                                  ref.invalidate(dashboardSummaryProvider);
                                },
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
                          if (items.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.sm),
                            ...items.map((item) {
                              final catName =
                                  (item['category_name'] ??
                                          (item['category'] as Map?)?['name'] ??
                                          'Kategori')
                                      .toString();
                              final itemSpent =
                                  (item['spent_amount'] ?? '0.00').toString();
                              final itemLimit =
                                  (item['allocated_amount'] ?? '0.00')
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
                                  trailing: Text(
                                    '${MoneyFormatter.formatIdr(itemSpent, currencyCode: currency)} / ${MoneyFormatter.formatIdr(itemLimit, currencyCode: currency)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 12.5,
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
