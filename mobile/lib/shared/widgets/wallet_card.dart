import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import 'section_header.dart';

class WalletCard extends StatelessWidget {
  final String name;
  final String typeLabel;
  final String balanceDecimal;
  final String currencyCode;
  final String visibility;
  final String? institutionName;
  final String? accountNumber;
  final String? colorHex;
  final bool compact;
  final VoidCallback? onTap;

  const WalletCard({
    super.key,
    required this.name,
    required this.typeLabel,
    required this.balanceDecimal,
    this.currencyCode = 'IDR',
    this.visibility = 'shared',
    this.institutionName,
    this.accountNumber,
    this.colorHex,
    this.compact = false,
    this.onTap,
  });

  IconData _resolveWalletIcon() {
    final lower = '$typeLabel $name ${institutionName ?? ''}'.toLowerCase();
    if (lower.contains('tunai') || lower.contains('cash')) {
      return Icons.payments_outlined;
    }
    if (lower.contains('dana') ||
        lower.contains('gopay') ||
        lower.contains('ovo') ||
        lower.contains('shopeepay') ||
        lower.contains('e-wallet') ||
        lower.contains('dompet')) {
      return Icons.smartphone_rounded;
    }
    if (lower.contains('kartu') || lower.contains('credit')) {
      return Icons.credit_card_rounded;
    }
    return Icons.account_balance_rounded;
  }

  String _subtitleText() {
    final parts = <String>[typeLabel];
    if (institutionName != null && institutionName!.isNotEmpty) {
      parts.add(institutionName!);
    }
    if (accountNumber != null && accountNumber!.isNotEmpty) {
      final clean = accountNumber!.trim();
      final masked = clean.length > 4
          ? '•••• ${clean.substring(clean.length - 4)}'
          : clean;
      parts.add(masked);
    }
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppColors.parseHex(colorHex);

    if (compact) {
      return Container(
        width: 210,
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppColors.softTint(context, accent),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child:
                          Icon(_resolveWalletIcon(), color: accent, size: 19),
                    ),
                    if (visibility == 'private')
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 15,
                        color: AppColors.warning,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  _subtitleText(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                CurrencyText(
                  amountDecimal: balanceDecimal,
                  currencyCode: currencyCode,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryOf(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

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
          padding: AppSpacing.cardPadding,
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.softTint(context, accent),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(_resolveWalletIcon(), color: accent, size: 22),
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
                      _subtitleText(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              CurrencyText(
                amountDecimal: balanceDecimal,
                currencyCode: currencyCode,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryOf(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
