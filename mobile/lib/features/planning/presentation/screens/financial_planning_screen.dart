import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/money_formatter.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../auth/presentation/providers/auth_provider.dart';

final planningOverviewProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final family = ref.watch(authNotifierProvider).activeFamily;
  if (family == null) {
    return <String, dynamic>{};
  }
  final api = ref.watch(apiClientProvider);
  final savingsResp = await api.get('/savings-goals');
  final debtsResp = await api.get('/debts');
  final billsResp = await api.get('/bills');
  final notifsResp = await api.get('/notifications');

  return {
    'savings': (savingsResp['data'] as List?) ?? const [],
    'debts': (debtsResp['data'] as List?) ?? const [],
    'bills': (billsResp['data'] as List?) ?? const [],
    'notifications': (notifsResp['data'] as List?) ?? const [],
  };
});

class FinancialPlanningScreen extends ConsumerWidget {
  const FinancialPlanningScreen({super.key});

  Future<void> _showCreateSavingsDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final nameCtrl = TextEditingController();
    final targetCtrl = TextEditingController();

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buat Target Tabungan Baru'),
        content: Column(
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
              decoration: const InputDecoration(
                labelText: 'Target Nominal (IDR)',
                prefixText: 'Rp ',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final raw =
                  targetCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
              if (nameCtrl.text.trim().isEmpty || raw.isEmpty) {
                return;
              }
              await ref.read(apiClientProvider).post(
                '/savings-goals',
                data: {
                  'name': nameCtrl.text.trim(),
                  'target_amount': '$raw.00',
                },
              );
              if (ctx.mounted) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    if (created == true) {
      ref.invalidate(planningOverviewProvider);
    }
  }

  Future<void> _showCreateDebtDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final nameCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    String selectedType = 'payable';

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDialog) => AlertDialog(
          title: const Text('Catat Utang / Piutang'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedType,
                decoration: const InputDecoration(labelText: 'Jenis Catatan'),
                items: const [
                  DropdownMenuItem(
                    value: 'payable',
                    child: Text('Utang Keluarga (Payable)'),
                  ),
                  DropdownMenuItem(
                    value: 'receivable',
                    child: Text('Piutang / Dipinjam Pihak Lain (Receivable)'),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setStateDialog(() => selectedType = val);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama Pihak / Kreditor / Debitur',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Nominal Pokok (IDR)',
                  prefixText: 'Rp ',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                final raw =
                    amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
                if (nameCtrl.text.trim().isEmpty || raw.isEmpty) {
                  return;
                }
                await ref.read(apiClientProvider).post(
                  '/debts',
                  data: {
                    'type': selectedType,
                    'counterparty_name': nameCtrl.text.trim(),
                    'principal_amount': '$raw.00',
                  },
                );
                if (ctx.mounted) {
                  Navigator.of(ctx).pop(true);
                }
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );

    if (created == true) {
      ref.invalidate(planningOverviewProvider);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overviewAsync = ref.watch(planningOverviewProvider);
    final theme = Theme.of(context);

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Perencanaan & Notifikasi'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Tabungan'),
              Tab(text: 'Utang & Piutang'),
              Tab(text: 'Tagihan'),
              Tab(text: 'Notifikasi'),
            ],
          ),
        ),
        body: overviewAsync.when(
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
            final notifications = (payload['notifications'] as List)
                .whereType<Map<String, dynamic>>()
                .toList();

            return TabBarView(
              children: [
                // 1. Tabungan
                ListView(
                  padding: AppSpacing.screenPadding,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () =>
                          _showCreateSavingsDialog(context, ref),
                      icon: const Icon(Icons.savings_outlined),
                      label: const Text('Buat Target Tabungan'),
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
                          margin:
                              const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: Padding(
                            padding: AppSpacing.cardPadding,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      (g['name'] ?? '').toString(),
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    Text(
                                      '${pct.toStringAsFixed(1)}%',
                                      style: const TextStyle(
                                        color: AppColors.primary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                LinearProgressIndicator(
                                  value: (pct / 100.0).clamp(0.0, 1.0),
                                  color: AppColors.primary,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                Text(
                                  'Terkumpul: ${MoneyFormatter.formatIdr((g['current_amount'] ?? '0.00').toString())} / ${MoneyFormatter.formatIdr((g['target_amount'] ?? '0.00').toString())}',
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
                    ElevatedButton.icon(
                      onPressed: () => _showCreateDebtDialog(context, ref),
                      icon: const Icon(Icons.assignment_outlined),
                      label: const Text('Catat Utang / Piutang Baru'),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (debts.isEmpty)
                      const EmptyStateView(
                        title: 'Tidak Ada Catatan Utang / Piutang',
                        message:
                            'Catat kewajiban cicilan atau piutang keluarga agar terpantau rapi.',
                      )
                    else
                      ...debts.map((d) {
                        final isPayable = d['type'] == 'payable';
                        return Card(
                          margin:
                              const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: ListTile(
                            leading: Icon(
                              isPayable
                                  ? Icons.call_made_rounded
                                  : Icons.call_received_rounded,
                              color: isPayable
                                  ? AppColors.expense
                                  : AppColors.income,
                            ),
                            title: Text(
                              (d['counterparty_name'] ?? '').toString(),
                            ),
                            subtitle: Text(
                              'Sisa: ${MoneyFormatter.formatIdr((d['remaining_amount'] ?? '0.00').toString())} dari ${MoneyFormatter.formatIdr((d['principal_amount'] ?? '0.00').toString())}',
                            ),
                            trailing: Chip(
                              label: Text(
                                (d['status'] ?? 'active')
                                    .toString()
                                    .toUpperCase(),
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),

                // 3. Tagihan
                bills.isEmpty
                    ? const EmptyStateView(
                        title: 'Belum Ada Tagihan Rutin',
                        message:
                            'Kelola pengingat tagihan listrik, air, internet, dan sekolah keluarga.',
                      )
                    : ListView.separated(
                        padding: AppSpacing.screenPadding,
                        itemCount: bills.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (ctx, i) {
                          final b = bills[i];
                          return Card(
                            child: ListTile(
                              leading: const Icon(
                                Icons.event_repeat_rounded,
                                color: AppColors.warning,
                              ),
                              title: Text((b['name'] ?? '').toString()),
                              subtitle: Text(
                                'Jatuh Tempo: ${(b['next_due_date'] ?? '').toString().substring(0, 10)}',
                              ),
                              trailing: Text(
                                MoneyFormatter.formatIdr(
                                  (b['amount'] ?? '0.00').toString(),
                                ),
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          );
                        },
                      ),

                // 4. Notifikasi
                notifications.isEmpty
                    ? const EmptyStateView(
                        title: 'Belum Ada Notifikasi',
                        message:
                            'Pemberitahuan pencapaian tabungan, anggaran, dan jatuh tempo akan muncul di sini.',
                        icon: Icons.notifications_none_rounded,
                      )
                    : ListView.separated(
                        padding: AppSpacing.screenPadding,
                        itemCount: notifications.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (ctx, i) {
                          final n = notifications[i];
                          final isUnread = n['read_at'] == null;
                          return Card(
                            child: ListTile(
                              leading: Icon(
                                isUnread
                                    ? Icons.notifications_active_rounded
                                    : Icons.notifications_none_rounded,
                                color: isUnread
                                    ? AppColors.primary
                                    : Colors.grey,
                              ),
                              title: Text((n['title'] ?? '').toString()),
                              subtitle: Text((n['body'] ?? '').toString()),
                            ),
                          );
                        },
                      ),
              ],
            );
          },
        ),
      ),
    );
  }
}
