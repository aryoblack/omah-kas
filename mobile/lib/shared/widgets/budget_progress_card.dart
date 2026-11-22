import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/money_formatter.dart';

class BudgetProgressCard extends StatelessWidget {
  final String budgetedDecimal;
  final String spentDecimal;
  final String remainingDecimal;
  final double utilizationPercent;
  final String currencyCode;

  const BudgetProgressCard({
    super.key,
    required this.budgetedDecimal,
    required this.spentDecimal,
    required this.remainingDecimal,
    required this.utilizationPercent,
    this.currencyCode = 'IDR',
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clampedRatio = (utilizationPercent / 100.0).clamp(0.0, 1.0);

    final Color barColor;
    if (utilizationPercent > 100) {
      barColor = AppColors.expense;
    } else if (utilizationPercent >= 80) {
      barColor = AppColors.warning;
    } else {
      barColor = AppColors.primary;
    }

    return Card(
      child: Padding(
        padding: AppSpacing.cardPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Progres Anggaran Bulan Ini',
                  style: theme.textTheme.labelLarge,
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: barColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${utilizationPercent.toStringAsFixed(1)}%',
                    style: TextStyle(
                      color: barColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: clampedRatio,
                minHeight: 9,
                backgroundColor: barColor.withValues(alpha: 0.15),
                valueColor: AlwaysStoppedAnimation<Color>(barColor),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Terpakai', style: theme.textTheme.bodySmall),
                    Text(
                      MoneyFormatter.formatIdr(
                        spentDecimal,
                        currencyCode: currencyCode,
                      ),
                      style: theme.textTheme.labelLarge,
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Sisa Anggaran', style: theme.textTheme.bodySmall),
                    Text(
                      MoneyFormatter.formatIdr(
                        remainingDecimal,
                        currencyCode: currencyCode,
                      ),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: barColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
