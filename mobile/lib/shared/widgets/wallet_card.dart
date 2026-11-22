import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/money_formatter.dart';

class WalletCard extends StatelessWidget {
  final String name;
  final String typeLabel;
  final String balanceDecimal;
  final String currencyCode;
  final String visibility;
  final String? institutionName;
  final String? colorHex;
  final VoidCallback? onTap;

  const WalletCard({
    super.key,
    required this.name,
    required this.typeLabel,
    required this.balanceDecimal,
    this.currencyCode = 'IDR',
    this.visibility = 'shared',
    this.institutionName,
    this.colorHex,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppColors.parseHex(colorHex);

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: AppSpacing.cardPadding,
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.account_balance_wallet_rounded,
                  color: accent,
                ),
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
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                        if (visibility == 'private') ...[
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.lock_outline_rounded,
                            size: 15,
                            color: AppColors.warning,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      institutionName != null && institutionName!.isNotEmpty
                          ? '$typeLabel • $institutionName'
                          : typeLabel,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                MoneyFormatter.formatIdr(
                  balanceDecimal,
                  currencyCode: currencyCode,
                ),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
