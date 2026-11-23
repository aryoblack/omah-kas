import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/money_formatter.dart';
import '../../../../shared/widgets/fintech_buttons.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../budgets/presentation/screens/budgets_screen.dart';
import '../../../dashboard/presentation/screens/dashboard_screen.dart';
import '../../../reports/presentation/screens/reports_screen.dart';
import '../../../transactions/presentation/screens/transaction_list_screen.dart';
import '../../../wallets/presentation/screens/wallets_screen.dart';

class ActivityLogFilterNotifier extends Notifier<String> {
  @override
  String build() => 'all';

  void setFilter(String value) => state = value;
}

final activityLogFilterProvider =
    NotifierProvider<ActivityLogFilterNotifier, String>(
  ActivityLogFilterNotifier.new,
);

final activityLogsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final family = ref.watch(authNotifierProvider).activeFamily;
  final filter = ref.watch(activityLogFilterProvider);
  if (family == null) {
    return const [];
  }
  final resp = await ref.watch(apiClientProvider).get(
    '/activity-logs',
    queryParameters: {'filter': filter, 'per_page': 50},
  );
  final raw = resp['data'];
  if (raw is List) {
    return raw.whereType<Map<String, dynamic>>().toList();
  }
  return const [];
});

class ActivityLogScreen extends ConsumerWidget {
  const ActivityLogScreen({super.key});

  String _formatActionLabel(String action) {
    final lower = action.toLowerCase();
    if (lower.endsWith('.deleted')) {
      return 'Hapus • ${action.replaceAll('.deleted', '').replaceAll('_', ' ')}';
    }
    if (lower.endsWith('.updated')) {
      return 'Edit • ${action.replaceAll('.updated', '').replaceAll('_', ' ')}';
    }
    if (lower.endsWith('.created')) {
      return 'Tambah • ${action.replaceAll('.created', '').replaceAll('_', ' ')}';
    }
    return action;
  }

  String _summarizeValues(dynamic map) {
    if (map is! Map || map.isEmpty) {
      return '';
    }
    const moneyKeys = {
      'amount',
      'target_amount',
      'principal_amount',
      'total_amount',
      'remaining_amount',
      'initial_balance',
      'new_current_amount',
    };
    const labelMap = {
      'amount': 'Nominal',
      'target_amount': 'Target',
      'principal_amount': 'Nominal Pokok',
      'total_amount': 'Total',
      'remaining_amount': 'Sisa',
      'initial_balance': 'Saldo Awal',
      'new_current_amount': 'Terkumpul',
      'name': 'Nama',
      'description': 'Deskripsi',
      'counterparty_name': 'Pihak',
      'frequency': 'Frekuensi',
      'status': 'Status',
    };
    return map.entries.take(4).map((e) {
      final key = e.key.toString();
      final label = labelMap[key] ?? key;
      final rawVal = e.value?.toString() ?? '-';
      final formattedVal = moneyKeys.contains(key)
          ? MoneyFormatter.formatIdr(rawVal)
          : rawVal;
      return '$label: $formattedVal';
    }).join(' • ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeFilter = ref.watch(activityLogFilterProvider);
    final logsAsync = ref.watch(activityLogsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Edit & Hapus'),
        actions: [
          IconButton(
            tooltip: 'Muat Ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.invalidate(activityLogsProvider),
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
                        label: 'Semua',
                        selected: activeFilter == 'all',
                        onSelected: () => ref
                            .read(activityLogFilterProvider.notifier)
                            .setFilter('all'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppFilterChip(
                        label: 'Riwayat Edit',
                        icon: Icons.edit_outlined,
                        selected: activeFilter == 'updated',
                        onSelected: () => ref
                            .read(activityLogFilterProvider.notifier)
                            .setFilter('updated'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppFilterChip(
                        label: 'Riwayat Hapus',
                        icon: Icons.delete_outline_rounded,
                        selected: activeFilter == 'deleted',
                        onSelected: () => ref
                            .read(activityLogFilterProvider.notifier)
                            .setFilter('deleted'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppFilterChip(
                        label: 'Penambahan',
                        icon: Icons.add_circle_outline_rounded,
                        selected: activeFilter == 'created',
                        onSelected: () => ref
                            .read(activityLogFilterProvider.notifier)
                            .setFilter('created'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async {
                      ref.invalidate(activityLogsProvider);
                      await ref.read(activityLogsProvider.future);
                    },
                    child: logsAsync.when(
                      loading: () => const Padding(
                        padding: AppSpacing.screenPadding,
                        child: LoadingSkeleton(itemCount: 5),
                      ),
                      error: (err, _) => ErrorStateView(
                        message: err.toString(),
                        onRetry: () => ref.invalidate(activityLogsProvider),
                      ),
                      data: (logs) {
                        if (logs.isEmpty) {
                          return const EmptyState(
                            title: 'Belum Ada Riwayat',
                            message:
                                'Semua aktivitas edit, hapus, dan penambahan data keluarga akan tercatat otomatis di sini.',
                            icon: Icons.history_rounded,
                          );
                        }

                        return ListView.separated(
                          padding: AppSpacing.screenPadding,
                          itemCount: logs.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (ctx, i) {
                            final log = logs[i];
                            final action = (log['action'] ?? '').toString();
                            final isDelete = action.endsWith('.deleted');
                            final isUpdate = action.endsWith('.updated');
                            final color = isDelete
                                ? AppColors.expense
                                : (isUpdate
                                    ? AppColors.warning
                                    : AppColors.income);
                            final icon = isDelete
                                ? Icons.delete_outline_rounded
                                : (isUpdate
                                    ? Icons.edit_outlined
                                    : Icons.add_circle_outline_rounded);
                            final oldSummary =
                                _summarizeValues(log['old_values']);
                            final newSummary =
                                _summarizeValues(log['new_values']);
                            final createdAt = (log['created_at'] ?? '')
                                .toString()
                                .replaceAll('T', ' ');
                            final shortTime = createdAt.length >= 16
                                ? createdAt.substring(0, 16)
                                : createdAt;

                            return Container(
                              decoration: BoxDecoration(
                                color: AppColors.surfaceOf(context),
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.radiusMd,
                                ),
                                border: Border.all(
                                  color: AppColors.borderOf(context),
                                ),
                                boxShadow: AppSpacing.subtleCardShadow(context),
                              ),
                              padding: AppSpacing.cardPadding,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color:
                                          AppColors.softTint(context, color),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(icon, color: color, size: 19),
                                  ),
                                  const SizedBox(width: AppSpacing.md),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _formatActionLabel(action),
                                          style: theme.textTheme.labelLarge,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Oleh ${(log['actor_name'] ?? 'Sistem')} • $shortTime',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        if (oldSummary.isNotEmpty) ...[
                                          const SizedBox(height: 6),
                                          Text(
                                            'Sebelum: $oldSummary',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: AppColors.expense,
                                            ),
                                          ),
                                        ],
                                        if (newSummary.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            'Sesudah: $newSummary',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: AppColors.income,
                                            ),
                                          ),
                                        ],
                                        if (action == 'transaction.deleted' &&
                                            (log['auditable_uuid'] ?? '')
                                                .toString()
                                                .isNotEmpty) ...[
                                          const SizedBox(height: AppSpacing.sm),
                                          Align(
                                            alignment: Alignment.centerLeft,
                                            child: FilledButton.tonalIcon(
                                              onPressed: () async {
                                                final txUuid =
                                                    log['auditable_uuid']
                                                        .toString();
                                                final confirmed =
                                                    await ConfirmationDialog
                                                        .show(
                                                  context,
                                                  title:
                                                      'Pulihkan Transaksi?',
                                                  message:
                                                      'Transaksi yang terhapus akan dipulihkan kembali ke buku besar dan saldo rekening akan diperbarui.',
                                                  confirmLabel: 'Pulihkan',
                                                  cancelLabel: 'Batal',
                                                );
                                                if (!confirmed) {
                                                  return;
                                                }
                                                await ref
                                                    .read(apiClientProvider)
                                                    .post(
                                                      '/transactions/$txUuid/restore',
                                                    );
                                                ref.invalidate(
                                                  activityLogsProvider,
                                                );
                                                ref.invalidate(
                                                  transactionsListProvider,
                                                );
                                                ref.invalidate(
                                                  dashboardSummaryProvider,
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
                                                        'Transaksi berhasil dipulihkan.',
                                                      ),
                                                      backgroundColor:
                                                          AppColors.primary,
                                                    ),
                                                  );
                                                }
                                              },
                                              icon: const Icon(
                                                Icons.restore_rounded,
                                                size: 16,
                                              ),
                                              label: const Text('Pulihkan'),
                                              style: FilledButton.styleFrom(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: AppSpacing.md,
                                                  vertical: 4,
                                                ),
                                                minimumSize: Size.zero,
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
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
