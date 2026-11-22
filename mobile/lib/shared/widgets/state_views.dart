import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';

enum SyncVisualState { synced, pending, syncing, failed }

typedef SyncStatusBadge = SyncStatusIndicator;
typedef EmptyState = EmptyStateView;
typedef LoadingSkeleton = SkeletonLoadingList;

class SyncStatusIndicator extends StatelessWidget {
  final int pendingCount;
  final bool isOnline;
  final SyncVisualState? syncState;
  final VoidCallback? onTap;

  const SyncStatusIndicator({
    super.key,
    this.pendingCount = 0,
    this.isOnline = true,
    this.syncState,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final SyncVisualState resolvedState;
    if (syncState != null) {
      resolvedState = syncState!;
    } else if (!isOnline) {
      resolvedState =
          pendingCount > 0 ? SyncVisualState.pending : SyncVisualState.failed;
    } else if (pendingCount > 0) {
      resolvedState = SyncVisualState.syncing;
    } else {
      resolvedState = SyncVisualState.synced;
    }

    final Color badgeColor;
    final IconData icon;
    final String label;

    switch (resolvedState) {
      case SyncVisualState.synced:
        badgeColor = AppColors.primaryOf(context);
        icon = Icons.cloud_done_outlined;
        label = 'Tersinkron';
        break;
      case SyncVisualState.pending:
        badgeColor = AppColors.warning;
        icon = Icons.cloud_queue_rounded;
        label = pendingCount > 0
            ? 'Menunggu ($pendingCount)'
            : 'Menunggu sinkronisasi';
        break;
      case SyncVisualState.syncing:
        badgeColor = AppColors.secondary;
        icon = Icons.cloud_sync_outlined;
        label = pendingCount > 0
            ? 'Menyinkronkan ($pendingCount)'
            : 'Menyinkronkan';
        break;
      case SyncVisualState.failed:
        badgeColor = AppColors.expense;
        icon = Icons.cloud_off_rounded;
        label = pendingCount > 0 ? 'Offline ($pendingCount)' : 'Gagal/Offline';
        break;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md - 2,
          vertical: 5,
        ),
        decoration: BoxDecoration(
          color: AppColors.softTint(context, badgeColor),
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: badgeColor),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: badgeColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class EmptyStateView extends StatelessWidget {
  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyStateView({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = AppColors.primaryOf(context);

    return Center(
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.softTint(context, primary),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 30, color: primary),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: 210,
                child: ElevatedButton(
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorStateView extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;

  const ErrorStateView({
    super.key,
    required this.message,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: AppColors.softTint(context, AppColors.expense),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline_rounded,
                size: 30,
                color: AppColors.expense,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Terjadi Kesalahan',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.lg),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Coba Lagi'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class SkeletonLoadingList extends StatelessWidget {
  final int itemCount;

  const SkeletonLoadingList({super.key, this.itemCount = 4});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: itemCount,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (context, index) => Container(
        height: 74,
        decoration: BoxDecoration(
          color: AppColors.borderOf(context).withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
      ),
    );
  }
}
