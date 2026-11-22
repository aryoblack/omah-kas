import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';

class SearchableSelectOption<T> {
  final T value;
  final String label;
  final String? subtitle;

  const SearchableSelectOption({
    required this.value,
    required this.label,
    this.subtitle,
  });
}

class SearchableSelectField<T> extends StatelessWidget {
  final T? value;
  final List<SearchableSelectOption<T>> options;
  final String labelText;
  final String searchHint;
  final IconData? prefixIcon;
  final ValueChanged<T?> onChanged;

  const SearchableSelectField({
    super.key,
    required this.value,
    required this.options,
    required this.labelText,
    this.searchHint = 'Cari...',
    this.prefixIcon,
    required this.onChanged,
  });

  String get _selectedLabel {
    for (final opt in options) {
      if (opt.value == value) {
        return opt.label;
      }
    }
    return '';
  }

  Future<void> _openPicker(BuildContext context) async {
    final searchCtrl = TextEditingController();
    final picked = await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final trimmed = query.trim().toLowerCase();
            final filtered = trimmed.isEmpty
                ? options
                : options.where((opt) {
                    final inLabel = opt.label.toLowerCase().contains(trimmed);
                    final inSub = (opt.subtitle ?? '')
                        .toLowerCase()
                        .contains(trimmed);
                    return inLabel || inSub;
                  }).toList();

            return SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.only(
                  left: AppSpacing.lg,
                  right: AppSpacing.lg,
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.md,
                ),
                child: SizedBox(
                  height: MediaQuery.of(ctx).size.height * 0.62,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        labelText,
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextField(
                        controller: searchCtrl,
                        autofocus: false,
                        decoration: InputDecoration(
                          hintText: searchHint,
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: query.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded),
                                  onPressed: () {
                                    searchCtrl.clear();
                                    setModalState(() => query = '');
                                  },
                                )
                              : null,
                        ),
                        onChanged: (val) => setModalState(() => query = val),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Expanded(
                        child: filtered.isEmpty
                            ? Center(
                                child: Text(
                                  'Tidak ada pilihan yang cocok.',
                                  style: Theme.of(ctx).textTheme.bodyMedium,
                                ),
                              )
                            : ListView.separated(
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: 1),
                                itemBuilder: (_, index) {
                                  final opt = filtered[index];
                                  final isSelected = opt.value == value;
                                  return ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.sm,
                                    ),
                                    title: Text(
                                      opt.label,
                                      style: TextStyle(
                                        fontWeight: isSelected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isSelected
                                            ? AppColors.primaryOf(ctx)
                                            : null,
                                      ),
                                    ),
                                    subtitle: opt.subtitle != null
                                        ? Text(opt.subtitle!)
                                        : null,
                                    trailing: isSelected
                                        ? Icon(
                                            Icons.check_circle_rounded,
                                            color: AppColors.primaryOf(ctx),
                                          )
                                        : null,
                                    onTap: () => Navigator.of(ctx).pop(opt.value),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    searchCtrl.dispose();
    if (picked != null) {
      onChanged(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedText = _selectedLabel;
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      onTap: options.isEmpty ? null : () => _openPicker(context),
      child: InputDecorator(
        isEmpty: selectedText.isEmpty,
        decoration: InputDecoration(
          labelText: labelText,
          prefixIcon: prefixIcon != null ? Icon(prefixIcon) : null,
          suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded),
        ),
        child: Text(
          selectedText.isEmpty ? 'Pilih $labelText' : selectedText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: selectedText.isEmpty
              ? Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).hintColor,
                  )
              : Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }
}
