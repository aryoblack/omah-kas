import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/money_formatter.dart';
import '../../../../core/utils/thousands_separator_formatter.dart';
import '../../../../shared/widgets/fintech_buttons.dart';
import '../../../../shared/widgets/searchable_select_field.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../budgets/presentation/screens/budgets_screen.dart';
import '../../../dashboard/presentation/screens/dashboard_screen.dart';
import '../../../reports/presentation/screens/reports_screen.dart';
import '../../../transactions/presentation/screens/transaction_list_screen.dart';
import '../../../wallets/presentation/screens/wallets_screen.dart';

final planningOverviewProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  ref.watch(offlineBuildProvider);
  final family = ref.watch(authNotifierProvider).activeFamily;
  if (family == null) {
    return <String, dynamic>{};
  }
  if (ref.watch(isOfflineBuildProvider)) {
    final db = ref.watch(appDatabaseProvider);
    final savings = await db.getSavingsGoalsByFamily(family.id);
    final debts = await db.getDebtsByFamily(family.id);
    final bills = await db.getBillsByFamily(family.id);
    final recurring = await db.getRecurringTransactionsByFamily(family.id);
    return {
      'savings': savings,
      'debts': debts,
      'bills': bills,
      'recurring': recurring,
      'notifications': const [],
    };
  }
  final api = ref.watch(apiClientProvider);
  final savingsResp = await api.get('/savings-goals');
  final debtsResp = await api.get('/debts');
  final billsResp = await api.get('/bills');
  final recurringResp = await api.get('/recurring-transactions');
  final notifsResp = await api.get('/notifications');

  return {
    'savings': (savingsResp['data'] as List?) ?? const [],
    'debts': (debtsResp['data'] as List?) ?? const [],
    'bills': (billsResp['data'] as List?) ?? const [],
    'recurring': (recurringResp['data'] as List?) ?? const [],
    'notifications': (notifsResp['data'] as List?) ?? const [],
  };
});

class FinancialPlanningScreen extends ConsumerWidget {
  const FinancialPlanningScreen({super.key});

  Future<void> _showSavingsDialog(
    BuildContext context,
    WidgetRef ref, {
    Map<String, dynamic>? existing,
  }) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(
      text: (existing?['name'] ?? '').toString(),
    );
    final rawTarget =
        (existing?['target_amount'] ?? '').toString().split('.').first;
    final targetCtrl = TextEditingController(
      text: ThousandsSeparatorInputFormatter.formatDigits(rawTarget),
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isEdit ? 'Edit Target Tabungan' : 'Buat Target Tabungan Baru',
        ),
        content: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Target (Contoh: Dana Pendidikan)',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: targetCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [ThousandsSeparatorInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'Target Nominal (IDR)',
                    prefixText: 'Rp ',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              final raw = targetCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
              if (nameCtrl.text.trim().isEmpty || raw.isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Nama target dan nominal wajib diisi.'),
                    backgroundColor: AppColors.expense,
                  ),
                );
                return;
              }
              try {
                if (ref.read(isOfflineBuildProvider)) {
                  final db = ref.read(appDatabaseProvider);
                  final familyId =
                      ref.read(authNotifierProvider).activeFamily?.id ?? 1;
                  if (isEdit) {
                    final goalId =
                        (existing['uuid'] ?? existing['id'] ?? '').toString();
                    await db.upsertSavingsGoal({
                      ...existing,
                      'uuid': goalId,
                      'family_id': familyId,
                      'name': nameCtrl.text.trim(),
                      'target_amount': '$raw.00',
                    });
                  } else {
                    final localId = await db.nextOfflineId();
                    await db.upsertSavingsGoal({
                      'uuid': 'offline-goal-$localId',
                      'family_id': familyId,
                      'name': nameCtrl.text.trim(),
                      'target_amount': '$raw.00',
                      'current_amount': '0.00',
                    });
                  }
                } else if (isEdit) {
                  final goalId =
                      (existing['uuid'] ?? existing['id'] ?? '').toString();
                  await ref.read(apiClientProvider).put(
                    '/savings-goals/$goalId',
                    data: {
                      'name': nameCtrl.text.trim(),
                      'target_amount': '$raw.00',
                    },
                  );
                } else {
                  await ref.read(apiClientProvider).post(
                    '/savings-goals',
                    data: {
                      'name': nameCtrl.text.trim(),
                      'target_amount': '$raw.00',
                    },
                  );
                }
                if (ctx.mounted) {
                  Navigator.of(ctx).pop(true);
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(
                      content: Text('Gagal menyimpan target tabungan: $e'),
                      backgroundColor: AppColors.expense,
                    ),
                  );
                }
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (saved == true) {
      ref.invalidate(planningOverviewProvider);
    }
  }

  Future<void> _showSavingsDepositDialog(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> goal,
  ) async {
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Setor ke ${goal['name'] ?? 'Tabungan'}'),
        content: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [ThousandsSeparatorInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'Nominal Setoran (IDR)',
                    prefixText: 'Rp ',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (Opsional)',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              final raw = amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
              if (raw.isEmpty || int.parse(raw) <= 0) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Nominal setoran harus lebih dari Rp 0.'),
                    backgroundColor: AppColors.expense,
                  ),
                );
                return;
              }
              try {
                final goalId = (goal['uuid'] ?? goal['id'] ?? '').toString();
                if (ref.read(isOfflineBuildProvider)) {
                  await ref
                      .read(appDatabaseProvider)
                      .addSavingsDepositOffline(goalId, '$raw.00');
                } else {
                  await ref.read(apiClientProvider).post(
                    '/savings-goals/$goalId/entries',
                    data: {
                      'direction': 'credit',
                      'amount': '$raw.00',
                      if (notesCtrl.text.trim().isNotEmpty)
                        'notes': notesCtrl.text.trim(),
                    },
                  );
                }
                if (ctx.mounted) {
                  Navigator.of(ctx).pop(true);
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(
                      content: Text('Gagal mencatat setoran: $e'),
                      backgroundColor: AppColors.expense,
                    ),
                  );
                }
              }
            },
            child: const Text('Catat Setoran'),
          ),
        ],
      ),
    );
    if (saved == true) {
      ref.invalidate(planningOverviewProvider);
    }
  }

  Future<void> _confirmDeleteSavings(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> goal,
  ) async {
    final confirmed = await ConfirmationDialog.show(
      context,
      title: 'Hapus Target Tabungan?',
      message: 'Target "${goal['name'] ?? ''}" akan dihapus.',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (!confirmed) {
      return;
    }
    try {
      final goalId = (goal['uuid'] ?? goal['id'] ?? '').toString();
      if (ref.read(isOfflineBuildProvider)) {
        await ref.read(appDatabaseProvider).deleteLocalSavingsGoal(goalId);
      } else {
        await ref.read(apiClientProvider).delete('/savings-goals/$goalId');
      }
      ref.invalidate(planningOverviewProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Target tabungan berhasil dihapus.'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menghapus target tabungan: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    }
  }

  Future<void> _showDebtDialog(
    BuildContext context,
    WidgetRef ref, {
    Map<String, dynamic>? existing,
  }) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(
      text: (existing?['counterparty_name'] ?? '').toString(),
    );
    final rawAmt =
        (existing?['principal_amount'] ?? '').toString().split('.').first;
    final amountCtrl = TextEditingController(
      text: ThousandsSeparatorInputFormatter.formatDigits(rawAmt),
    );
    String selectedType = (existing?['type'] ?? 'payable').toString();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(isEdit ? 'Edit Utang / Piutang' : 'Catat Utang / Piutang'),
          content: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!isEdit) ...[
                    DropdownButtonFormField<String>(
                      initialValue: selectedType,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Jenis'),
                      items: const [
                        DropdownMenuItem(
                          value: 'payable',
                          child: Text(
                            'Utang (Kewajiban)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'receivable',
                          child: Text(
                            'Piutang (Tagihan ke Orang Lain)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setDialogState(() => selectedType = v);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Nama Pihak'),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: const [ThousandsSeparatorInputFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Nominal Pokok (IDR)',
                      prefixText: 'Rp ',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                final raw = amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
                if (nameCtrl.text.trim().isEmpty || raw.isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('Nama pihak dan nominal wajib diisi.'),
                      backgroundColor: AppColors.expense,
                    ),
                  );
                  return;
                }
                try {
                  if (ref.read(isOfflineBuildProvider)) {
                    final db = ref.read(appDatabaseProvider);
                    final familyId =
                        ref.read(authNotifierProvider).activeFamily?.id ?? 1;
                    if (isEdit) {
                      final debtId =
                          (existing['uuid'] ?? existing['id'] ?? '').toString();
                      await db.upsertDebt({
                        ...existing,
                        'uuid': debtId,
                        'family_id': familyId,
                        'counterparty_name': nameCtrl.text.trim(),
                        'principal_amount': '$raw.00',
                      });
                    } else {
                      final localId = await db.nextOfflineId();
                      await db.upsertDebt({
                        'uuid': 'offline-debt-$localId',
                        'family_id': familyId,
                        'type': selectedType,
                        'counterparty_name': nameCtrl.text.trim(),
                        'principal_amount': '$raw.00',
                        'remaining_amount': '$raw.00',
                        'status': 'active',
                      });
                    }
                  } else if (isEdit) {
                    final debtId =
                        (existing['uuid'] ?? existing['id'] ?? '').toString();
                    await ref.read(apiClientProvider).put(
                      '/debts/$debtId',
                      data: {
                        'counterparty_name': nameCtrl.text.trim(),
                        'principal_amount': '$raw.00',
                      },
                    );
                  } else {
                    await ref.read(apiClientProvider).post(
                      '/debts',
                      data: {
                        'type': selectedType,
                        'counterparty_name': nameCtrl.text.trim(),
                        'principal_amount': '$raw.00',
                      },
                    );
                  }
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop(true);
                  }
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text('Gagal menyimpan utang/piutang: $e'),
                        backgroundColor: AppColors.expense,
                      ),
                    );
                  }
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      ref.invalidate(planningOverviewProvider);
    }
  }

  Future<void> _showDebtPaymentDialog(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> debt,
  ) async {
    final amountCtrl = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Catat Cicilan — ${debt['counterparty_name'] ?? ''}'),
        content: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: TextField(
            controller: amountCtrl,
            keyboardType: TextInputType.number,
            inputFormatters: const [ThousandsSeparatorInputFormatter()],
            decoration: const InputDecoration(
              labelText: 'Nominal Pembayaran (IDR)',
              prefixText: 'Rp ',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () async {
              final raw = amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
              if (raw.isEmpty || int.parse(raw) <= 0) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Nominal pembayaran harus lebih dari Rp 0.'),
                    backgroundColor: AppColors.expense,
                  ),
                );
                return;
              }
              try {
                final debtId = (debt['uuid'] ?? debt['id'] ?? '').toString();
                if (ref.read(isOfflineBuildProvider)) {
                  await ref
                      .read(appDatabaseProvider)
                      .addDebtPaymentOffline(debtId, '$raw.00');
                } else {
                  await ref.read(apiClientProvider).post(
                    '/debts/$debtId/payments',
                    data: {'amount': '$raw.00'},
                  );
                }
                if (ctx.mounted) {
                  Navigator.of(ctx).pop(true);
                }
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(
                      content: Text('Gagal mencatat pembayaran: $e'),
                      backgroundColor: AppColors.expense,
                    ),
                  );
                }
              }
            },
            child: const Text('Simpan Pembayaran'),
          ),
        ],
      ),
    );
    if (saved == true) {
      ref.invalidate(planningOverviewProvider);
    }
  }

  Future<void> _confirmDeleteDebt(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> debt,
  ) async {
    final confirmed = await ConfirmationDialog.show(
      context,
      title: 'Hapus Catatan Utang/Piutang?',
      message: 'Catatan "${debt['counterparty_name'] ?? ''}" akan dihapus.',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (!confirmed) {
      return;
    }
    try {
      final debtId = (debt['uuid'] ?? debt['id'] ?? '').toString();
      if (ref.read(isOfflineBuildProvider)) {
        await ref.read(appDatabaseProvider).deleteLocalDebt(debtId);
      } else {
        await ref.read(apiClientProvider).delete('/debts/$debtId');
      }
      ref.invalidate(planningOverviewProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Catatan utang/piutang berhasil dihapus.'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menghapus utang/piutang: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    }
  }

  Future<void> _showBillDialog(
    BuildContext context,
    WidgetRef ref, {
    Map<String, dynamic>? existing,
  }) async {
    final isEdit = existing != null;
    final categories = await ref.read(categoriesListProvider.future);
    final expenseCategories =
        categories.where((c) => c.type == 'expense').toList();
    if (!context.mounted) {
      return;
    }

    final nameCtrl = TextEditingController(
      text: (existing?['name'] ?? '').toString(),
    );
    final rawAmt = (existing?['amount'] ?? '').toString().split('.').first;
    final amountCtrl = TextEditingController(
      text: ThousandsSeparatorInputFormatter.formatDigits(rawAmt),
    );
    int? selectedCategoryId =
        expenseCategories.isNotEmpty ? expenseCategories.first.id : null;
    DateTime dueDate = DateTime.tryParse(
          (existing?['next_due_date'] ?? '').toString(),
        ) ??
        DateTime.now().add(const Duration(days: 7));

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(isEdit ? 'Edit Tagihan Rutin' : 'Tambah Tagihan Rutin'),
          content: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama Tagihan (Contoh: Listrik PLN)',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: const [ThousandsSeparatorInputFormatter()],
                  decoration: const InputDecoration(
                    labelText: 'Nominal Tagihan (IDR)',
                    prefixText: 'Rp ',
                  ),
                ),
                if (!isEdit && expenseCategories.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  SearchableSelectField<int>(
                    value: selectedCategoryId,
                    labelText: 'Kategori',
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
                    onChanged: (v) =>
                        setDialogState(() => selectedCategoryId = v),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Jatuh Tempo'),
                  subtitle: Text(dueDate.toIso8601String().substring(0, 10)),
                  trailing: TextButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: dueDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setDialogState(() => dueDate = picked);
                      }
                    },
                    child: const Text('Ubah'),
                  ),
                ),
              ],
            ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () async {
                final raw = amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
                if (nameCtrl.text.trim().isEmpty || raw.isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('Nama tagihan dan nominal wajib diisi.'),
                      backgroundColor: AppColors.expense,
                    ),
                  );
                  return;
                }
                try {
                  if (ref.read(isOfflineBuildProvider)) {
                    final db = ref.read(appDatabaseProvider);
                    final familyId =
                        ref.read(authNotifierProvider).activeFamily?.id ?? 1;
                    if (isEdit) {
                      final billId =
                          (existing['uuid'] ?? existing['id'] ?? '').toString();
                      await db.upsertBill({
                        ...existing,
                        'uuid': billId,
                        'family_id': familyId,
                        'name': nameCtrl.text.trim(),
                        'amount': '$raw.00',
                        'next_due_date':
                            dueDate.toIso8601String().substring(0, 10),
                      });
                    } else {
                      if (selectedCategoryId == null) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('Silakan pilih kategori tagihan.'),
                            backgroundColor: AppColors.expense,
                          ),
                        );
                        return;
                      }
                      final localId = await db.nextOfflineId();
                      await db.upsertBill({
                        'uuid': 'offline-bill-$localId',
                        'family_id': familyId,
                        'category_id': selectedCategoryId,
                        'name': nameCtrl.text.trim(),
                        'amount': '$raw.00',
                        'frequency': 'monthly',
                        'next_due_date':
                            dueDate.toIso8601String().substring(0, 10),
                      });
                    }
                  } else if (isEdit) {
                    final billId =
                        (existing['uuid'] ?? existing['id'] ?? '').toString();
                    await ref.read(apiClientProvider).put(
                      '/bills/$billId',
                      data: {
                        'name': nameCtrl.text.trim(),
                        'amount': '$raw.00',
                        'next_due_date':
                            dueDate.toIso8601String().substring(0, 10),
                      },
                    );
                  } else {
                    if (selectedCategoryId == null) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text('Silakan pilih kategori tagihan.'),
                          backgroundColor: AppColors.expense,
                        ),
                      );
                      return;
                    }
                    await ref.read(apiClientProvider).post(
                      '/bills',
                      data: {
                        'category_id': selectedCategoryId,
                        'name': nameCtrl.text.trim(),
                        'amount': '$raw.00',
                        'frequency': 'monthly',
                        'next_due_date':
                            dueDate.toIso8601String().substring(0, 10),
                      },
                    );
                  }
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop(true);
                  }
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text('Gagal menyimpan tagihan: $e'),
                        backgroundColor: AppColors.expense,
                      ),
                    );
                  }
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      ref.invalidate(planningOverviewProvider);
    }
  }

  Future<void> _confirmDeleteBill(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> bill,
  ) async {
    final confirmed = await ConfirmationDialog.show(
      context,
      title: 'Hapus Tagihan Rutin?',
      message: 'Tagihan "${bill['name'] ?? ''}" akan dihapus.',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (!confirmed) {
      return;
    }
    try {
      final billId = (bill['uuid'] ?? bill['id'] ?? '').toString();
      if (ref.read(isOfflineBuildProvider)) {
        await ref.read(appDatabaseProvider).deleteLocalBill(billId);
      } else {
        await ref.read(apiClientProvider).delete('/bills/$billId');
      }
      ref.invalidate(planningOverviewProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tagihan rutin berhasil dihapus.'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menghapus tagihan: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    }
  }

  Future<void> _showCreateRecurringDialog(
    BuildContext context,
    WidgetRef ref, {
    Map<String, dynamic>? existing,
  }) async {
    final isEdit = existing != null;
    final wallets = await ref.read(walletsListProvider.future);
    final categories = await ref.read(categoriesListProvider.future);
    if (!context.mounted) {
      return;
    }

    final descCtrl = TextEditingController(
      text: (existing?['description'] ?? '').toString(),
    );
    final rawAmt = (existing?['amount'] ?? '').toString().split('.').first;
    final amountCtrl = TextEditingController(
      text: rawAmt.isEmpty
          ? ''
          : ThousandsSeparatorInputFormatter.formatDigits(rawAmt),
    );
    String selectedType = (existing?['type'] ?? 'expense').toString();
    String selectedFreq = (existing?['frequency'] ?? 'monthly').toString();
    int? selectedWalletId = (existing?['wallet_id'] as num?)?.toInt() ??
        (wallets.isNotEmpty ? wallets.first.id : null);
    int? selectedCategoryId = (existing?['category_id'] as num?)?.toInt() ??
        categories.where((c) => c.type == selectedType).firstOrNull?.id;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cats = categories.where((c) => c.type == selectedType).toList();
          final effCat = cats.any((c) => c.id == selectedCategoryId)
              ? selectedCategoryId
              : cats.firstOrNull?.id;

          return AlertDialog(
            title: Text(
              isEdit ? 'Edit Transaksi Berulang' : 'Buat Transaksi Berulang',
            ),
            content: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!isEdit) ...[
                      DropdownButtonFormField<String>(
                        initialValue: selectedType,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Tipe'),
                      items: const [
                        DropdownMenuItem(
                          value: 'expense',
                          child: Text('Pengeluaran'),
                        ),
                        DropdownMenuItem(
                          value: 'income',
                          child: Text('Pemasukan'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setDialogState(() {
                            selectedType = v;
                            selectedCategoryId = null;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Deskripsi (Contoh: Gaji Bulanan / KPR)',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: const [ThousandsSeparatorInputFormatter()],
                    decoration: const InputDecoration(
                      labelText: 'Nominal (IDR)',
                      prefixText: 'Rp ',
                    ),
                  ),
                  if (wallets.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.md),
                    SearchableSelectField<int>(
                      value: selectedWalletId,
                      labelText: 'Rekening',
                      searchHint: 'Cari rekening...',
                      prefixIcon: Icons.account_balance_wallet_outlined,
                      options: wallets
                          .map(
                            (w) => SearchableSelectOption<int>(
                              value: w.id,
                              label: w.name,
                            ),
                          )
                          .toList(),
                      onChanged: (v) =>
                          setDialogState(() => selectedWalletId = v),
                    ),
                  ],
                  if (cats.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.md),
                    SearchableSelectField<int>(
                      value: effCat,
                      labelText: 'Kategori',
                      searchHint: 'Cari kategori...',
                      prefixIcon: Icons.category_outlined,
                      options: cats
                          .map(
                            (c) => SearchableSelectOption<int>(
                              value: c.id,
                              label: c.name,
                            ),
                          )
                          .toList(),
                      onChanged: (v) =>
                          setDialogState(() => selectedCategoryId = v),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  DropdownButtonFormField<String>(
                    initialValue: selectedFreq,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Frekuensi'),
                    items: const [
                      DropdownMenuItem(value: 'daily', child: Text('Harian')),
                      DropdownMenuItem(
                        value: 'weekly',
                        child: Text('Mingguan'),
                      ),
                      DropdownMenuItem(
                        value: 'monthly',
                        child: Text('Bulanan'),
                      ),
                      DropdownMenuItem(
                        value: 'yearly',
                        child: Text('Tahunan'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setDialogState(() => selectedFreq = v);
                      }
                    },
                  ),
                ],
              ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () async {
                  final raw =
                      amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
                  if (selectedWalletId == null || raw.isEmpty) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(
                        content: Text('Rekening dan nominal wajib diisi.'),
                        backgroundColor: AppColors.expense,
                      ),
                    );
                    return;
                  }
                  try {
                    if (ref.read(isOfflineBuildProvider)) {
                      final db = ref.read(appDatabaseProvider);
                      final familyId =
                          ref.read(authNotifierProvider).activeFamily?.id ?? 1;
                      if (isEdit) {
                        final recId =
                            (existing['uuid'] ?? existing['id'] ?? '')
                                .toString();
                        await db.upsertRecurringTransaction({
                          ...existing,
                          'uuid': recId,
                          'family_id': familyId,
                          'wallet_id': selectedWalletId,
                          'category_id': effCat,
                          'amount': '$raw.00',
                          'frequency': selectedFreq,
                          'description': descCtrl.text.trim(),
                        });
                      } else {
                        final localId = await db.nextOfflineId();
                        await db.upsertRecurringTransaction({
                          'uuid': 'offline-rec-$localId',
                          'family_id': familyId,
                          'wallet_id': selectedWalletId,
                          'category_id': effCat,
                          'type': selectedType,
                          'amount': '$raw.00',
                          'frequency': selectedFreq,
                          'next_run_date':
                              DateTime.now().toIso8601String().substring(0, 10),
                          'description': descCtrl.text.trim(),
                        });
                      }
                    } else if (isEdit) {
                      final recId =
                          (existing['uuid'] ?? existing['id'] ?? '').toString();
                      await ref.read(apiClientProvider).put(
                        '/recurring-transactions/$recId',
                        data: {
                          'wallet_id': selectedWalletId,
                          'category_id': effCat,
                          'amount': '$raw.00',
                          'frequency': selectedFreq,
                          'description': descCtrl.text.trim(),
                        },
                      );
                    } else {
                      await ref.read(apiClientProvider).post(
                        '/recurring-transactions',
                        data: {
                          'wallet_id': selectedWalletId,
                          'category_id': effCat,
                          'type': selectedType,
                          'amount': '$raw.00',
                          'frequency': selectedFreq,
                          'next_run_date':
                              DateTime.now().toIso8601String().substring(0, 10),
                          'description': descCtrl.text.trim(),
                        },
                      );
                    }
                    if (ctx.mounted) {
                      Navigator.of(ctx).pop(true);
                    }
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text('Gagal menyimpan transaksi rutin: $e'),
                          backgroundColor: AppColors.expense,
                        ),
                      );
                    }
                  }
                },
                child: const Text('Simpan'),
              ),
            ],
          );
        },
      ),
    );
    if (saved == true) {
      ref.invalidate(planningOverviewProvider);
    }
  }

  Future<void> _confirmDeleteRecurring(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> recurring,
  ) async {
    final confirmed = await ConfirmationDialog.show(
      context,
      title: 'Hapus Transaksi Rutin?',
      message:
          'Jadwal "${recurring['description'] ?? 'Transaksi Rutin'}" akan dihapus.',
      confirmLabel: 'Hapus',
      cancelLabel: 'Batal',
      isDestructive: true,
    );
    if (!confirmed) {
      return;
    }
    try {
      final recId = (recurring['uuid'] ?? recurring['id'] ?? '').toString();
      if (ref.read(isOfflineBuildProvider)) {
        await ref
            .read(appDatabaseProvider)
            .deleteLocalRecurringTransaction(recId);
      } else {
        await ref.read(apiClientProvider).delete('/recurring-transactions/$recId');
      }
      ref.invalidate(planningOverviewProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Transaksi rutin berhasil dihapus.'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menghapus transaksi rutin: $e'),
            backgroundColor: AppColors.expense,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overviewAsync = ref.watch(planningOverviewProvider);
    final theme = Theme.of(context);

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Perencanaan & Notifikasi'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Tabungan'),
              Tab(text: 'Utang & Piutang'),
              Tab(text: 'Tagihan'),
              Tab(text: 'Rutin'),
              Tab(text: 'Notifikasi'),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: overviewAsync.when(
                loading: () => const Padding(
                  padding: AppSpacing.screenPadding,
                  child: SkeletonLoadingList(itemCount: 4),
                ),
                error: (err, _) => ErrorStateView(
                  message: err.toString(),
                  onRetry: () => ref.invalidate(planningOverviewProvider),
                ),
                data: (payload) {
                  final savings = (payload['savings'] as List)
                      .whereType<Map<String, dynamic>>()
                      .toList();
                  final debts = (payload['debts'] as List)
                      .whereType<Map<String, dynamic>>()
                      .toList();
                  final bills = (payload['bills'] as List)
                      .whereType<Map<String, dynamic>>()
                      .toList();
                  final recurring = (payload['recurring'] as List?)
                          ?.whereType<Map<String, dynamic>>()
                          .toList() ??
                      const <Map<String, dynamic>>[];
                  final notifications = (payload['notifications'] as List)
                      .whereType<Map<String, dynamic>>()
                      .toList();

                  return TabBarView(
                    children: [
                      // 1. Tabungan
                      ListView(
                        padding: AppSpacing.screenPadding,
                        children: [
                          PrimaryButton(
                            label: 'Buat Target Tabungan',
                            icon: Icons.savings_outlined,
                            onPressed: () => _showSavingsDialog(context, ref),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          if (savings.isEmpty)
                            const EmptyStateView(
                              title: 'Belum Ada Target Tabungan',
                              message:
                                  'Mulai rencanakan tabungan pendidikan, dana darurat, atau liburan keluarga.',
                            )
                          else
                            ...savings.map((g) {
                              final pct = double.tryParse(
                                    (g['progress_percent'] ?? '0').toString(),
                                  ) ??
                                  0.0;
                              return Card(
                                margin: const EdgeInsets.only(
                                  bottom: AppSpacing.sm,
                                ),
                                child: Padding(
                                  padding: AppSpacing.cardPadding,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              (g['name'] ?? 'Target')
                                                  .toString(),
                                              style:
                                                  theme.textTheme.titleMedium,
                                            ),
                                          ),
                                          Text(
                                            '${pct.toStringAsFixed(0)}%',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Setor Tabungan',
                                            icon: const Icon(
                                              Icons.add_circle_outline_rounded,
                                              size: 20,
                                              color: AppColors.primary,
                                            ),
                                            onPressed: () =>
                                                _showSavingsDepositDialog(
                                              context,
                                              ref,
                                              g,
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Edit Target',
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                              size: 19,
                                            ),
                                            onPressed: () => _showSavingsDialog(
                                              context,
                                              ref,
                                              existing: g,
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Hapus Target',
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 19,
                                              color: AppColors.expense,
                                            ),
                                            onPressed: () =>
                                                _confirmDeleteSavings(
                                              context,
                                              ref,
                                              g,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: AppSpacing.sm),
                                      LinearProgressIndicator(
                                        value: (pct / 100).clamp(0.0, 1.0),
                                        minHeight: 8,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      const SizedBox(height: AppSpacing.sm),
                                      Text(
                                        'Terkumpul ${MoneyFormatter.formatIdr((g['current_amount'] ?? '0.00').toString())} dari ${MoneyFormatter.formatIdr((g['target_amount'] ?? '0.00').toString())}',
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),

                      // 2. Utang & Piutang
                      ListView(
                        padding: AppSpacing.screenPadding,
                        children: [
                          PrimaryButton(
                            label: 'Catat Utang / Piutang',
                            icon: Icons.handshake_outlined,
                            onPressed: () => _showDebtDialog(context, ref),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          if (debts.isEmpty)
                            const EmptyStateView(
                              title: 'Tidak Ada Utang / Piutang',
                              message:
                                  'Semua catatan kewajiban dan piutang keluarga bersih.',
                            )
                          else
                            ...debts.map((d) {
                              final isPayable = d['type'] == 'payable';
                              final accent = isPayable
                                  ? AppColors.expense
                                  : AppColors.income;
                              final statusRaw =
                                  (d['status'] ?? 'active').toString();
                              final statusLabel = switch (statusRaw) {
                                'paid' || 'settled' => 'Lunas',
                                'partial' => 'Sebagian',
                                _ => 'Aktif',
                              };
                              return Card(
                                margin: const EdgeInsets.only(
                                  bottom: AppSpacing.sm,
                                ),
                                child: Padding(
                                  padding: AppSpacing.cardPadding,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: AppColors.softTint(
                                                context,
                                                accent,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Icon(
                                              isPayable
                                                  ? Icons
                                                      .arrow_circle_up_outlined
                                                  : Icons
                                                      .arrow_circle_down_outlined,
                                              color: accent,
                                              size: 21,
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.md),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  (d['counterparty_name'] ??
                                                          'Pihak')
                                                      .toString(),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme.titleMedium,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '${isPayable ? 'Utang' : 'Piutang'} • Status: $statusLabel',
                                                  style:
                                                      theme.textTheme.bodySmall,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.sm),
                                          Text(
                                            MoneyFormatter.formatIdr(
                                              (d['remaining_amount'] ?? '0.00')
                                                  .toString(),
                                            ),
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: accent,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: AppSpacing.sm),
                                      const Divider(height: 1),
                                      const SizedBox(height: AppSpacing.xs),
                                      Row(
                                        children: [
                                          TextButton.icon(
                                            onPressed: () => _showDebtDialog(
                                              context,
                                              ref,
                                              existing: d,
                                            ),
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                              size: 16,
                                            ),
                                            label: const Text('Edit'),
                                          ),
                                          TextButton.icon(
                                            onPressed: () => _confirmDeleteDebt(
                                              context,
                                              ref,
                                              d,
                                            ),
                                            style: TextButton.styleFrom(
                                              foregroundColor:
                                                  AppColors.expense,
                                            ),
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 16,
                                            ),
                                            label: const Text('Hapus'),
                                          ),
                                          const Spacer(),
                                          FilledButton.tonalIcon(
                                            onPressed: () =>
                                                _showDebtPaymentDialog(
                                              context,
                                              ref,
                                              d,
                                            ),
                                            icon: const Icon(
                                              Icons.payments_outlined,
                                              size: 16,
                                            ),
                                            label: const Text('Cicil'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),

                      // 3. Tagihan
                      ListView(
                        padding: AppSpacing.screenPadding,
                        children: [
                          PrimaryButton(
                            label: 'Tambah Tagihan Rutin',
                            icon: Icons.event_repeat_rounded,
                            onPressed: () => _showBillDialog(context, ref),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          if (bills.isEmpty)
                            const EmptyStateView(
                              title: 'Belum Ada Tagihan Rutin',
                              message:
                                  'Jadwalkan tagihan listrik, internet, atau cicilan bulanan agar tidak terlewat.',
                              icon: Icons.event_note_outlined,
                            )
                          else
                            ...bills.map((b) {
                              return Card(
                                margin: const EdgeInsets.only(
                                  bottom: AppSpacing.sm,
                                ),
                                child: Padding(
                                  padding: AppSpacing.cardPadding,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: AppColors.softTint(
                                                context,
                                                AppColors.warning,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: const Icon(
                                              Icons.event_repeat_rounded,
                                              color: AppColors.warning,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.md),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  (b['name'] ?? 'Tagihan')
                                                      .toString(),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme.titleMedium,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  'Jatuh tempo: ${(b['next_due_date'] ?? '-').toString()}',
                                                  style:
                                                      theme.textTheme.bodySmall,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.sm),
                                          Text(
                                            MoneyFormatter.formatIdr(
                                              (b['amount'] ?? '0.00')
                                                  .toString(),
                                            ),
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: AppSpacing.sm),
                                      const Divider(height: 1),
                                      const SizedBox(height: AppSpacing.xs),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          TextButton.icon(
                                            onPressed: () => _showBillDialog(
                                              context,
                                              ref,
                                              existing: b,
                                            ),
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                              size: 16,
                                            ),
                                            label: const Text('Edit'),
                                          ),
                                          TextButton.icon(
                                            onPressed: () => _confirmDeleteBill(
                                              context,
                                              ref,
                                              b,
                                            ),
                                            style: TextButton.styleFrom(
                                              foregroundColor:
                                                  AppColors.expense,
                                            ),
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 16,
                                            ),
                                            label: const Text('Hapus'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),

                      // 4. Transaksi Berulang (Rutin)
                      ListView(
                        padding: AppSpacing.screenPadding,
                        children: [
                          PrimaryButton(
                            label: 'Tambah Jadwal Rutin',
                            icon: Icons.autorenew_rounded,
                            onPressed: () =>
                                _showCreateRecurringDialog(context, ref),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          if (recurring.isEmpty)
                            const EmptyStateView(
                              title: 'Belum Ada Transaksi Rutin',
                              message:
                                  'Atur jadwal gaji bulanan, uang sekolah, atau iuran rutin agar sekali klik langsung tercatat.',
                              icon: Icons.autorenew_rounded,
                            )
                          else
                            ...recurring.map((r) {
                              final recId =
                                  (r['uuid'] ?? r['id'] ?? '').toString();
                              final isIncome = r['type'] == 'income';
                              final accent = isIncome
                                  ? AppColors.income
                                  : AppColors.expense;
                              final freqLabel = switch (
                                  (r['frequency'] ?? 'monthly').toString()) {
                                'daily' => 'Harian',
                                'weekly' => 'Mingguan',
                                'yearly' => 'Tahunan',
                                _ => 'Bulanan',
                              };
                              return Card(
                                margin: const EdgeInsets.only(
                                  bottom: AppSpacing.sm,
                                ),
                                child: Padding(
                                  padding: AppSpacing.cardPadding,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              color: AppColors.softTint(
                                                context,
                                                accent,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Icon(
                                              Icons.autorenew_rounded,
                                              color: accent,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.md),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  (r['description'] ??
                                                          'Transaksi Rutin')
                                                      .toString(),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme.titleMedium,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  '$freqLabel • Berikutnya: ${(r['next_run_date'] ?? '-')}',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style:
                                                      theme.textTheme.bodySmall,
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: AppSpacing.sm),
                                          Text(
                                            MoneyFormatter.formatIdr(
                                              (r['amount'] ?? '0.00')
                                                  .toString(),
                                            ),
                                            style: theme.textTheme.titleMedium
                                                ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: accent,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: AppSpacing.sm),
                                      const Divider(height: 1),
                                      const SizedBox(height: AppSpacing.xs),
                                      Row(
                                        children: [
                                          TextButton.icon(
                                            onPressed: () =>
                                                _showCreateRecurringDialog(
                                              context,
                                              ref,
                                              existing: r,
                                            ),
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                              size: 16,
                                            ),
                                            label: const Text('Edit'),
                                          ),
                                          TextButton.icon(
                                            onPressed: () =>
                                                _confirmDeleteRecurring(
                                              context,
                                              ref,
                                              r,
                                            ),
                                            style: TextButton.styleFrom(
                                              foregroundColor:
                                                  AppColors.expense,
                                            ),
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 16,
                                            ),
                                            label: const Text('Hapus'),
                                          ),
                                          const Spacer(),
                                          FilledButton.tonal(
                                            onPressed: () async {
                                              try {
                                                if (ref.read(
                                                  isOfflineBuildProvider,
                                                )) {
                                                  final familyId = ref
                                                          .read(
                                                            authNotifierProvider,
                                                          )
                                                          .activeFamily
                                                          ?.id ??
                                                      1;
                                                  await ref
                                                      .read(appDatabaseProvider)
                                                      .runRecurringTransactionOffline(
                                                        familyId,
                                                        r,
                                                      );
                                                } else {
                                                  await ref
                                                      .read(apiClientProvider)
                                                      .post(
                                                        '/recurring-transactions/$recId/run',
                                                      );
                                                }
                                                ref.invalidate(
                                                  planningOverviewProvider,
                                                );
                                                ref.invalidate(
                                                  dashboardSummaryProvider,
                                                );
                                                ref.invalidate(
                                                  transactionsListProvider,
                                                );
                                                ref.invalidate(
                                                  walletsListProvider,
                                                );
                                                ref.invalidate(
                                                  reportsPayloadProvider,
                                                );
                                                ref.invalidate(
                                                  budgetsListProvider,
                                                );
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    const SnackBar(
                                                      content: Text(
                                                        'Transaksi rutin berhasil dicatat.',
                                                      ),
                                                      backgroundColor:
                                                          AppColors.primary,
                                                    ),
                                                  );
                                                }
                                              } catch (e) {
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        'Gagal menjalankan transaksi rutin: $e',
                                                      ),
                                                      backgroundColor:
                                                          AppColors.expense,
                                                    ),
                                                  );
                                                }
                                              }
                                            },
                                            child: const Text('Jalankan'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                        ],
                      ),

                      // 5. Notifikasi
                      ListView(
                        padding: AppSpacing.screenPadding,
                        children: [
                          if (notifications.isNotEmpty) ...[
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: () async {
                                  if (!ref.read(isOfflineBuildProvider)) {
                                    await ref
                                        .read(apiClientProvider)
                                        .post('/notifications/read-all');
                                  }
                                  ref.invalidate(planningOverviewProvider);
                                },
                                icon: const Icon(Icons.done_all_rounded, size: 18),
                                label: const Text('Tandai Semua Dibaca'),
                              ),
                            ),
                          ],
                          if (notifications.isEmpty)
                            const EmptyStateView(
                              title: 'Belum Ada Notifikasi',
                              message:
                                  'Peringatan anggaran, tagihan jatuh tempo, dan status tabungan akan muncul di sini.',
                              icon: Icons.notifications_none_rounded,
                            )
                          else
                            ...notifications.map((n) {
                              final isRead = n['read_at'] != null;
                              return Card(
                                margin: const EdgeInsets.only(
                                  bottom: AppSpacing.sm,
                                ),
                                child: ListTile(
                                  leading: Icon(
                                    isRead
                                        ? Icons.notifications_none_rounded
                                        : Icons.notifications_active_rounded,
                                    color: isRead
                                        ? AppColors.textSecondaryLight
                                        : AppColors.primary,
                                  ),
                                  title: Text(
                                    (n['title'] ?? 'Notifikasi').toString(),
                                  ),
                                  subtitle: Text((n['body'] ?? '').toString()),
                                ),
                              );
                            }),
                        ],
                      ),
                    ],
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
