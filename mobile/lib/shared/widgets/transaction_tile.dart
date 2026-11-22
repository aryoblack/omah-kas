import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/money_formatter.dart';
import 'section_header.dart';

typedef TransactionItem = TransactionTile;

class TransactionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final String amountDecimal;
  final String type; // income, expense, transfer
  final String visibility; // shared, private
  final String currencyCode;
  final String? categoryName;
  final String? syncStatus;
  final VoidCallback? onTap;

  const TransactionTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.amountDecimal,
    required this.type,
    this.visibility = 'shared',
    this.currencyCode = 'IDR',
    this.categoryName,
    this.syncStatus,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final Color accent;
    final String signPrefix;

    switch (type) {
      case 'income':
        accent = AppColors.income;
        signPrefix = '+';
        break;
      case 'transfer':
        accent = AppColors.transfer;
        signPrefix = '';
        break;
      default:
        accent = AppColors.expense;
        signPrefix = '-';
    }

    final formattedAmount =
        '$signPrefix${MoneyFormatter.formatIdr(amountDecimal, currencyCode: currencyCode)}';

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.borderOf(context)),
        boxShadow: AppSpacing.subtleCardShadow(context),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              CategoryIcon(
                categoryName: categoryName ?? subtitle,
                type: type,
                size: 42,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge,
                          ),
                        ),
                        if (visibility == 'private') ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.lock_outline_rounded,
                            size: 14,
                            color: AppColors.warning,
                          ),
                        ],
                        if (syncStatus == 'pending') ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.cloud_upload_outlined,
                            size: 14,
                            color: AppColors.warning,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                formattedAmount,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
