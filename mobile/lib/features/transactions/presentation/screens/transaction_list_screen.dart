import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/fintech_buttons.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/transaction_tile.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/repositories/transaction_repository_impl.dart';
import '../../domain/entities/transaction_entity.dart';

class TransactionTypeFilterNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setFilter(String? value) => state = value;
}

final transactionTypeFilterProvider =
    NotifierProvider<TransactionTypeFilterNotifier, String?>(
  TransactionTypeFilterNotifier.new,
);

class TransactionSearchNotifier extends Notifier<String> {
  @override
  String build() => '';

  void setQuery(String value) => state = value;
}

final transactionSearchProvider =
    NotifierProvider<TransactionSearchNotifier, String>(
  TransactionSearchNotifier.new,
);

class TransactionDateRangeNotifier extends Notifier<DateTimeRange?> {
  @override
  DateTimeRange? build() => null;

  void setRange(DateTimeRange? value) => state = value;
}

final transactionDateRangeProvider =
    NotifierProvider<TransactionDateRangeNotifier, DateTimeRange?>(
  TransactionDateRangeNotifier.new,
);

final transactionsListProvider =
    FutureProvider.autoDispose<List<TransactionEntity>>((ref) async {
  final family = ref.watch(authNotifierProvider).activeFamily;
  final typeFilter = ref.watch(transactionTypeFilterProvider);
  final search = ref.watch(transactionSearchProvider);
  final dateRange = ref.watch(transactionDateRangeProvider);
  if (family == null) {
    return const [];
  }
  return ref.watch(transactionRepositoryProvider).getTransactions(
        familyId: family.id,
        type: typeFilter,
        search: search,
        dateFrom: dateRange?.start.toIso8601String().substring(0, 10),
        dateTo: dateRange?.end.toIso8601String().substring(0, 10),
      );
});

class TransactionListScreen extends ConsumerStatefulWidget {
  const TransactionListScreen({super.key});

  @override
  ConsumerState<TransactionListScreen> createState() =>
      _TransactionListScreenState();
}

class _TransactionListScreenState extends ConsumerState<TransactionListScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) {
        ref.read(transactionSearchProvider.notifier).setQuery(value.trim());
      }
    });
  }

  Future<void> _pickDateRange() async {
    final current = ref.read(transactionDateRangeProvider);
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2),
      initialDateRange: current ??
          DateTimeRange(
            start: DateTime(now.year, now.month, 1),
            end: now,
          ),
    );
    if (picked != null) {
      ref.read(transactionDateRangeProvider.notifier).setRange(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeFilter = ref.watch(transactionTypeFilterProvider);
    final dateRange = ref.watch(transactionDateRangeProvider);
    final txAsync = ref.watch(transactionsListProvider);
    final family = ref.watch(authNotifierProvider).activeFamily;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Transaksi'),
        actions: [
          IconButton(
            tooltip: 'Filter Tanggal',
            icon: Icon(
              Icons.date_range_rounded,
              color: dateRange != null ? AppColors.primaryOf(context) : null,
            ),
            onPressed: _pickDateRange,
          ),
          IconButton(
            tooltip: 'Muat Ulang',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.invalidate(transactionsListProvider),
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.xs,
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    decoration: InputDecoration(
                      hintText: 'Cari deskripsi atau catatan transaksi...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                ref
                                    .read(transactionSearchProvider.notifier)
                                    .setQuery('');
                                setState(() {});
                              },
                            )
                          : null,
                      isDense: true,
                    ),
                  ),
                ),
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
                        selected: activeFilter == null,
                        onSelected: () => ref
                            .read(transactionTypeFilterProvider.notifier)
                            .setFilter(null),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppFilterChip(
                        label: 'Pemasukan',
                        icon: Icons.south_west_rounded,
                        selected: activeFilter == 'income',
                        onSelected: () => ref
                            .read(transactionTypeFilterProvider.notifier)
                            .setFilter('income'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppFilterChip(
                        label: 'Pengeluaran',
                        icon: Icons.north_east_rounded,
                        selected: activeFilter == 'expense',
                        onSelected: () => ref
                            .read(transactionTypeFilterProvider.notifier)
                            .setFilter('expense'),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      AppFilterChip(
                        label: 'Transfer',
                        icon: Icons.swap_horiz_rounded,
                        selected: activeFilter == 'transfer',
                        onSelected: () => ref
                            .read(transactionTypeFilterProvider.notifier)
                            .setFilter('transfer'),
                      ),
                      if (dateRange != null) ...[
                        const SizedBox(width: AppSpacing.sm),
                        AppFilterChip(
                          label:
                              '${dateRange.start.toIso8601String().substring(0, 10)} – ${dateRange.end.toIso8601String().substring(0, 10)} ✕',
                          icon: Icons.calendar_today_rounded,
                          selected: true,
                          onSelected: () => ref
                              .read(transactionDateRangeProvider.notifier)
                              .setRange(null),
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async {
                      ref.invalidate(transactionsListProvider);
                      await ref.read(transactionsListProvider.future);
                    },
                    child: txAsync.when(
                      loading: () => const Padding(
                        padding: AppSpacing.screenPadding,
                        child: LoadingSkeleton(itemCount: 6),
                      ),
                      error: (err, _) => ErrorStateView(
                        message: err.toString(),
                        onRetry: () => ref.invalidate(transactionsListProvider),
                      ),
                      data: (items) => items.isEmpty
                          ? EmptyState(
                              title: 'Tidak Ada Transaksi',
                              message:
                                  'Belum ada transaksi pada filter ini. Ketuk tombol Tambah untuk mencatat.',
                              icon: Icons.receipt_long_outlined,
                              actionLabel: 'Tambah Transaksi',
                              onAction: () => context.go('/add-transaction'),
                            )
                          : ListView.separated(
                              padding: AppSpacing.screenPadding,
                              itemCount: items.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppSpacing.sm),
                              itemBuilder: (ctx, i) {
                                final tx = items[i];
                                return TransactionItem(
                                  title: tx.displayTitle,
                                  subtitle: tx.displaySubtitle,
                                  amountDecimal: tx.amount,
                                  type: tx.type,
                                  visibility: tx.visibility,
                                  currencyCode:
                                      family?.currencyCode ?? 'IDR',
                                  categoryName: tx.categoryName,
                                  syncStatus: tx.syncStatus,
                                  onTap: () =>
                                      context.push('/transactions/${tx.uuid}'),
                                );
                              },
                            ),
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
