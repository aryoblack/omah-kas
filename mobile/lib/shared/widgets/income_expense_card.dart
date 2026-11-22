import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import 'section_header.dart';

class SummaryCard extends StatelessWidget {
  final String label;
  final String amountDecimal;
  final String currencyCode;
  final IconData icon;
  final Color accentColor;
  final VoidCallback? onTap;

  const SummaryCard({
    super.key,
    required this.label,
    required this.amountDecimal,
    required this.icon,
    required this.accentColor,
    this.currencyCode = 'IDR',
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          padding: const EdgeInsets.all(AppSpacing.md + 2),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.softTint(context, accentColor),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: accentColor, size: 20),
              ),
              const SizedBox(width: AppSpacing.sm + 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 3),
                    CurrencyText(
                      amountDecimal: amountDecimal,
                      currencyCode: currencyCode,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: accentColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class IncomeExpenseCard extends StatelessWidget {
  final String incomeDecimal;
  final String expenseDecimal;
  final String currencyCode;

  const IncomeExpenseCard({
    super.key,
    required this.incomeDecimal,
    required this.expenseDecimal,
    this.currencyCode = 'IDR',
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SummaryCard(
            label: 'Pemasukan',
            amountDecimal: incomeDecimal,
            currencyCode: currencyCode,
            icon: Icons.south_west_rounded,
            accentColor: AppColors.income,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: SummaryCard(
            label: 'Pengeluaran',
            amountDecimal: expenseDecimal,
            currencyCode: currencyCode,
            icon: Icons.north_east_rounded,
            accentColor: AppColors.expense,
          ),
        ),
      ],
    );
  }
}
