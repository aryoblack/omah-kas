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
  final bool borderless;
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
    this.borderless = false,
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

    final content = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(borderless ? 12 : 18),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: borderless ? AppSpacing.md : AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            CategoryIcon(
              categoryName: categoryName ?? subtitle,
              type: type,
              size: 44,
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
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: accent,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );

    if (borderless) {
      return content;
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderOf(context)),
        boxShadow: AppSpacing.subtleCardShadow(context),
      ),
      child: content,
    );
  }
}
