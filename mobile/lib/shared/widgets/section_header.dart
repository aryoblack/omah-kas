import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/money_formatter.dart';

class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;

  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium,
          ),
        ),
        if (trailing != null)
          trailing!
        else if (actionLabel != null && onAction != null)
          TextButton.icon(
            onPressed: onAction,
            icon: const Icon(Icons.chevron_right_rounded, size: 18),
            label: Text(actionLabel!),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
      ],
    );
  }
}

class CurrencyText extends StatelessWidget {
  final String amountDecimal;
  final String currencyCode;
  final bool showSign;
  final bool hidden;
  final TextStyle? style;
  final TextAlign? textAlign;

  const CurrencyText({
    super.key,
    required this.amountDecimal,
    this.currencyCode = 'IDR',
    this.showSign = false,
    this.hidden = false,
    this.style,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) {
    final display = hidden
        ? '$currencyCode •••••••'
        : MoneyFormatter.formatIdr(
            amountDecimal,
            currencyCode: currencyCode,
            showSign: showSign,
          );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: Text(
        display,
        key: ValueKey<String>(display),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: textAlign,
        style: style,
      ),
    );
  }
}

class CategoryIcon extends StatelessWidget {
  final String? categoryName;
  final String type; // income, expense, transfer
  final double size;

  const CategoryIcon({
    super.key,
    this.categoryName,
    this.type = 'expense',
    this.size = 42,
  });

  @override
  Widget build(BuildContext context) {
    final Color accent;
    final IconData icon;
    final lower = (categoryName ?? '').toLowerCase();

    if (type == 'income') {
      accent = AppColors.income;
      icon = Icons.south_west_rounded;
    } else if (type == 'transfer') {
      accent = AppColors.transfer;
      icon = Icons.swap_horiz_rounded;
    } else {
      accent = AppColors.expense;
      if (lower.contains('makan') || lower.contains('belanja')) {
        icon = Icons.shopping_bag_outlined;
      } else if (lower.contains('transport') || lower.contains('bensin')) {
        icon = Icons.directions_car_outlined;
      } else if (lower.contains('listrik') ||
          lower.contains('air') ||
          lower.contains('tagihan') ||
          lower.contains('internet')) {
        icon = Icons.receipt_outlined;
      } else if (lower.contains('sehat') || lower.contains('obat')) {
        icon = Icons.medical_services_outlined;
      } else if (lower.contains('sekolah') || lower.contains('pendidikan')) {
        icon = Icons.school_outlined;
      } else {
        icon = Icons.north_east_rounded;
      }
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.softTint(context, accent),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: accent, size: size * 0.48),
    );
  }
}

class FamilySelector extends StatelessWidget {
  final String familyName;
  final VoidCallback? onTap;
  final bool onDarkBackground;

  const FamilySelector({
    super.key,
    required this.familyName,
    this.onTap,
    this.onDarkBackground = true,
  });

  @override
  Widget build(BuildContext context) {
    final fgColor =
        onDarkBackground ? Colors.white : AppColors.primaryOf(context);
    final bgColor = onDarkBackground
        ? Colors.white.withValues(alpha: 0.16)
        : AppColors.softTint(context, AppColors.primary);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 6,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
          border: onDarkBackground
              ? Border.all(color: Colors.white.withValues(alpha: 0.2))
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.family_restroom_rounded, color: fgColor, size: 15),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                familyName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fgColor,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 4),
              Icon(Icons.keyboard_arrow_down_rounded, color: fgColor, size: 16),
            ],
          ],
        ),
      ),
    );
  }
}
