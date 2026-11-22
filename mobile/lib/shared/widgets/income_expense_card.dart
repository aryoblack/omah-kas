import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/money_formatter.dart';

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
          child: _MetricTile(
            label: 'Pemasukan',
            amount: MoneyFormatter.formatIdr(
              incomeDecimal,
              currencyCode: currencyCode,
            ),
            icon: Icons.arrow_downward_rounded,
            accentColor: AppColors.income,
            softBg: AppColors.incomeSoft,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: _MetricTile(
            label: 'Pengeluaran',
            amount: MoneyFormatter.formatIdr(
              expenseDecimal,
              currencyCode: currencyCode,
            ),
            icon: Icons.arrow_upward_rounded,
            accentColor: AppColors.expense,
            softBg: AppColors.expenseSoft,
          ),
        ),
      ],
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String amount;
  final IconData icon;
  final Color accentColor;
  final Color softBg;

  const _MetricTile({
    required this.label,
    required this.amount,
    required this.icon,
    required this.accentColor,
    required this.softBg,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md + 2),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: softBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: accentColor, size: 20),
            ),
            const SizedBox(width: AppSpacing.sm + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    amount,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 14,
                      color: accentColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
