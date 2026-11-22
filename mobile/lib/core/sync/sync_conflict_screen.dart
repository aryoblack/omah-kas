import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/app_database.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/money_formatter.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/dashboard/presentation/screens/dashboard_screen.dart';
import '../../features/transactions/presentation/screens/transaction_list_screen.dart';
import '../../features/wallets/presentation/screens/wallets_screen.dart';
import '../../shared/widgets/state_views.dart';
import 'sync_engine.dart';

final pendingConflictsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final family = ref.watch(authNotifierProvider).activeFamily;
  if (family == null) {
    return const [];
  }
  return ref.watch(appDatabaseProvider).getPendingConflicts(family.id);
});

class SyncConflictResolutionScreen extends ConsumerStatefulWidget {
  const SyncConflictResolutionScreen({super.key});

  @override
  ConsumerState<SyncConflictResolutionScreen> createState() =>
      _SyncConflictResolutionScreenState();
}

class _SyncConflictResolutionScreenState
    extends ConsumerState<SyncConflictResolutionScreen> {
  bool _isSyncing = false;

  Future<void> _runSyncNow() async {
    final family = ref.read(authNotifierProvider).activeFamily;
    if (family == null) {
      return;
    }
    setState(() => _isSyncing = true);
    try {
      final report =
          await ref.read(syncEngineProvider).synchronize(family.id);
      ref.invalidate(pendingConflictsProvider);
      ref.invalidate(dashboardSummaryProvider);
      ref.invalidate(transactionsListProvider);
      ref.invalidate(walletsListProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Sinkronisasi selesai: ${report.pushedCount} dikirim, ${report.pulledCount} diterima, ${report.conflictCount} konflik.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSyncing = false);
      }
    }
  }

  Future<void> _runBootstrapResync() async {
    final family = ref.read(authNotifierProvider).activeFamily;
    if (family == null) {
      return;
    }
    setState(() => _isSyncing = true);
    try {
      final cursor =
          await ref.read(syncEngineProvider).bootstrapFullResync(family.id);
      ref.invalidate(pendingConflictsProvider);
      ref.invalidate(dashboardSummaryProvider);
      ref.invalidate(transactionsListProvider);
      ref.invalidate(walletsListProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Sinkronisasi ulang penuh selesai (Cursor Server #$cursor).',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSyncing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final conflictsAsync = ref.watch(pendingConflictsProvider);
    final family = ref.watch(authNotifierProvider).activeFamily;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pusat Sinkronisasi & Konflik'),
        actions: [
          IconButton(
            tooltip: 'Sinkronisasi Ulang Penuh (Bootstrap)',
            icon: const Icon(Icons.cloud_download_outlined),
            onPressed: _isSyncing ? null : _runBootstrapResync,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: AppSpacing.screenPadding,
          child: ElevatedButton.icon(
            onPressed: _isSyncing ? null : _runSyncNow,
            icon: const Icon(Icons.sync_rounded),
            label: Text(
              _isSyncing ? 'Menyinkronkan...' : 'Sinkronkan Sekarang',
            ),
          ),
        ),
      ),
      body: conflictsAsync.when(
        loading: () => const Padding(
          padding: AppSpacing.screenPadding,
          child: SkeletonLoadingList(itemCount: 3),
        ),
        error: (err, _) => ErrorStateView(
          message: err.toString(),
          onRetry: () => ref.invalidate(pendingConflictsProvider),
        ),
        data: (conflicts) {
          if (conflicts.isEmpty) {
            return const EmptyStateView(
              title: 'Tidak Ada Konflik Data',
              message:
                  'Seluruh perubahan transaksi offline Anda selaras dengan buku besar server.',
              icon: Icons.verified_outlined,
            );
          }

          return ListView.separated(
            padding: AppSpacing.screenPadding,
            itemCount: conflicts.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (ctx, i) {
              final c = conflicts[i];
              final localMap = jsonDecode(
                (c['local_payload_json'] ?? '{}').toString(),
              ) as Map<String, dynamic>;
              final serverMap = jsonDecode(
                (c['server_payload_json'] ?? '{}').toString(),
              ) as Map<String, dynamic>;

              return Card(
                child: Padding(
                  padding: AppSpacing.cardPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              'Konflik Revisi (${c['entity_type'].toString().toUpperCase()})',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          Chip(
                            label: Text(
                              'v${c['base_revision']} vs Server v${c['server_revision']}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ],
                      ),
                      if (c['conflict_reason'] != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          c['conflict_reason'].toString(),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                      const Divider(height: AppSpacing.xl),
                      Row(
                        children: [
                          Expanded(
                            child: _VersionComparisonBox(
                              title: 'Versi Perangkat Ini',
                              amount: MoneyFormatter.formatIdr(
                                (localMap['amount'] ?? '0.00').toString(),
                              ),
                              description:
                                  (localMap['description'] ?? '-').toString(),
                              accent: AppColors.secondary,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: _VersionComparisonBox(
                              title: 'Versi Server',
                              amount: MoneyFormatter.formatIdr(
                                (serverMap['amount'] ?? '0.00').toString(),
                              ),
                              description:
                                  (serverMap['description'] ?? '-').toString(),
                              accent: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: family == null
                                  ? null
                                  : () async {
                                      await ref
                                          .read(syncEngineProvider)
                                          .resolveConflictAcceptServer(
                                            familyId: family.id,
                                            conflictRow: c,
                                          );
                                      ref.invalidate(pendingConflictsProvider);
                                      ref.invalidate(transactionsListProvider);
                                      ref.invalidate(dashboardSummaryProvider);
                                    },
                              child: const Text('Gunakan Versi Server'),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: family == null
                                  ? null
                                  : () async {
                                      await ref
                                          .read(syncEngineProvider)
                                          .resolveConflictKeepLocal(
                                            familyId: family.id,
                                            conflictRow: c,
                                          );
                                      ref.invalidate(pendingConflictsProvider);
                                      ref.invalidate(transactionsListProvider);
                                      ref.invalidate(dashboardSummaryProvider);
                                    },
                              child: const Text('Gunakan Versi Perangkat'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _VersionComparisonBox extends StatelessWidget {
  final String title;
  final String amount;
  final String description;
  final Color accent;

  const _VersionComparisonBox({
    required this.title,
    required this.amount,
    required this.description,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            amount,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
