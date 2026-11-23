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

  List<Color> _cardGradientColors(Color accent) {
    final hsl = HSLColor.fromColor(accent);
    final darker = hsl.withLightness((hsl.lightness * 0.78).clamp(0.14, 0.42));
    return [accent, darker.toColor()];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppColors.parseHex(colorHex, fallback: AppColors.primary);

    if (compact) {
      final gradientColors = _cardGradientColors(accent);
      return Container(
        width: 224,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            colors: gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withValues(alpha: 0.22),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: [
                  Positioned(
                    right: -20,
                    top: -20,
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withValues(alpha: 0.1),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                _resolveWalletIcon(),
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (visibility == 'private')
                                  const Padding(
                                    padding: EdgeInsets.only(right: 6),
                                    child: Icon(
                                      Icons.lock_outline_rounded,
                                      size: 14,
                                      color: Colors.white70,
                                    ),
                                  ),
                                Icon(
                                  Icons.contactless_outlined,
                                  color: Colors.white.withValues(alpha: 0.72),
                                  size: 18,
                                ),
                              ],
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _subtitleText(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.78),
                                fontSize: 11.5,
                              ),
                            ),
                            const SizedBox(height: 10),
                            CurrencyText(
                              amountDecimal: balanceDecimal,
                              currencyCode: currencyCode,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceOf(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderOf(context)),
        boxShadow: AppSpacing.subtleCardShadow(context),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: AppSpacing.cardPadding,
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppColors.softTint(context, accent),
                  borderRadius: BorderRadius.circular(14),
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
