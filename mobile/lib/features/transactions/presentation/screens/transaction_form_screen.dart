import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/thousands_separator_formatter.dart';
import '../../../../shared/widgets/fintech_buttons.dart';
import '../../../../shared/widgets/searchable_select_field.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../budgets/presentation/screens/budgets_screen.dart';
import '../../../dashboard/presentation/screens/dashboard_screen.dart';
import '../../../reports/presentation/screens/reports_screen.dart';
import '../../../wallets/domain/entities/wallet_entity.dart';
import '../../../wallets/presentation/screens/wallets_screen.dart';
import '../../data/repositories/transaction_repository_impl.dart';
import 'transaction_list_screen.dart';

class TransactionFormScreen extends ConsumerStatefulWidget {
  const TransactionFormScreen({super.key});

  @override
  ConsumerState<TransactionFormScreen> createState() =>
      _TransactionFormScreenState();
}

class _TransactionFormScreenState extends ConsumerState<TransactionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _notesController = TextEditingController();

  String _selectedType = 'expense'; // income, expense, transfer
  String _selectedVisibility = 'shared'; // shared, private
  int? _selectedWalletId;
  int? _selectedDestinationWalletId;
  int? _selectedCategoryId;
  DateTime _selectedDate = DateTime.now();
  bool _isSubmitting = false;
  String? _errorMessage;
  XFile? _pickedReceipt;

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit(
    List<WalletEntity> wallets,
    List<CategoryEntity> categories,
  ) async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final family = ref.read(authNotifierProvider).activeFamily;
    if (family == null) {
      return;
    }

    final walletId =
        _selectedWalletId ?? (wallets.isNotEmpty ? wallets.first.id : null);
    if (walletId == null) {
      setState(() {
        _errorMessage =
            'Tambahkan minimal 1 rekening terlebih dahulu sebelum mencatat transaksi.';
      });
      return;
    }

    final filteredCategories = categories
        .where((c) => c.type == _selectedType)
        .toList();
    final categoryId = _selectedType == 'transfer'
        ? null
        : (_selectedCategoryId ??
            (filteredCategories.isNotEmpty
                ? filteredCategories.first.id
                : null));

    if (_selectedType == 'transfer') {
      if (_selectedDestinationWalletId == null ||
          _selectedDestinationWalletId == walletId) {
        setState(() {
          _errorMessage =
              'Pilih rekening tujuan transfer yang berbeda dari rekening asal.';
        });
        return;
      }
    } else if (categoryId == null) {
      setState(() {
        _errorMessage = 'Pilih kategori transaksi.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final rawDigits =
          _amountController.text.replaceAll(RegExp(r'[^0-9]'), '');
      final amountDecimal = '${rawDigits.isEmpty ? '0' : rawDigits}.00';

      final selectedWallet =
          wallets.where((w) => w.id == walletId).firstOrNull;
      final destWallet = wallets
          .where((w) => w.id == _selectedDestinationWalletId)
          .firstOrNull;
      final selectedCategory =
          categories.where((c) => c.id == categoryId).firstOrNull;

      final createdTx =
          await ref.read(transactionRepositoryProvider).createTransaction(
                familyId: family.id,
                type: _selectedType,
                visibility: ref.read(isOfflineBuildProvider)
                    ? 'private'
                    : _selectedVisibility,
                walletId: walletId,
                walletName: selectedWallet?.name,
                destinationWalletId: _selectedDestinationWalletId,
                destinationWalletName: destWallet?.name,
                categoryId: categoryId,
                categoryName: selectedCategory?.name,
                amountDecimal: amountDecimal,
                transactionDate: _selectedDate.toIso8601String(),
                description: _descriptionController.text.trim(),
                notes: _notesController.text.trim(),
              );

      if (_pickedReceipt != null && !kIsWeb) {
        try {
          await ref.read(transactionRepositoryProvider).uploadAttachment(
                transactionUuid: createdTx.uuid,
                filePath: _pickedReceipt!.path,
              );
        } catch (_) {
          // Transaction is already saved; ignore optional receipt upload failure
        }
      }

      ref.invalidate(dashboardSummaryProvider);
      ref.invalidate(transactionsListProvider);
      ref.invalidate(walletsListProvider);
      ref.invalidate(reportsPayloadProvider);
      ref.invalidate(budgetsListProvider);

      if (!mounted) {
        return;
      }

      _amountController.clear();
      _descriptionController.clear();
      _notesController.clear();
      setState(() => _pickedReceipt = null);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Transaksi berhasil disimpan.'),
          backgroundColor: AppColors.primary,
        ),
      );
      context.go('/transactions');
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final walletsAsync = ref.watch(walletsListProvider);
    final categoriesAsync = ref.watch(categoriesListProvider);

    final wallets = walletsAsync.value ?? const <WalletEntity>[];
    final allCategories = categoriesAsync.value ?? const <CategoryEntity>[];
    final filteredCategories =
        allCategories.where((c) => c.type == _selectedType).toList();

    final effectiveWalletId = _selectedWalletId ??
        (wallets.isNotEmpty ? wallets.first.id : null);
    final effectiveCategoryId = _selectedCategoryId != null &&
            filteredCategories.any((c) => c.id == _selectedCategoryId)
        ? _selectedCategoryId
        : (filteredCategories.isNotEmpty ? filteredCategories.first.id : null);

    return Scaffold(
      appBar: AppBar(title: const Text('Catat Transaksi Cepat')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: AppSpacing.screenPadding,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceOf(context),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(color: AppColors.borderOf(context)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _TxTypePill(
                              label: 'Pengeluaran',
                              icon: Icons.north_east_rounded,
                              activeColor: AppColors.expense,
                              selected: _selectedType == 'expense',
                              onTap: () => setState(() {
                                _selectedType = 'expense';
                                _selectedCategoryId = null;
                              }),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: _TxTypePill(
                              label: 'Pemasukan',
                              icon: Icons.south_west_rounded,
                              activeColor: AppColors.income,
                              selected: _selectedType == 'income',
                              onTap: () => setState(() {
                                _selectedType = 'income';
                                _selectedCategoryId = null;
                              }),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: _TxTypePill(
                              label: 'Transfer',
                              icon: Icons.swap_horiz_rounded,
                              activeColor: AppColors.transfer,
                              selected: _selectedType == 'transfer',
                              onTap: () => setState(() {
                                _selectedType = 'transfer';
                                _selectedCategoryId = null;
                              }),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.softTint(context, AppColors.expense),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                        ),
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: AppColors.expense),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    TextFormField(
                      key: const Key('tx_amount_field'),
                      controller: _amountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: const [
                        ThousandsSeparatorInputFormatter(),
                      ],
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Nominal (IDR)',
                        prefixText: 'Rp ',
                      ),
                      validator: (val) {
                        final digits =
                            (val ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                        final parsed = int.tryParse(digits) ?? 0;
                        if (parsed <= 0) {
                          return 'Nominal harus lebih besar dari Rp 0';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final preset in const [
                            ('50rb', '50.000'),
                            ('100rb', '100.000'),
                            ('250rb', '250.000'),
                            ('500rb', '500.000'),
                            ('1jt', '1.000.000'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: AppFilterChip(
                                label: preset.$1,
                                selected: _amountController.text == preset.$2,
                                onSelected: () {
                                  setState(() {
                                    _amountController.text = preset.$2;
                                  });
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                SearchableSelectField<int>(
                  value: effectiveWalletId,
                  labelText: _selectedType == 'transfer'
                      ? 'Rekening Asal'
                      : (_selectedType == 'income'
                          ? 'Rekening Tujuan'
                          : 'Rekening Sumber'),
                  searchHint: 'Cari rekening...',
                  prefixIcon: Icons.account_balance_wallet_outlined,
                  options: wallets
                      .map(
                        (w) => SearchableSelectOption<int>(
                          value: w.id,
                          label: '${w.name} (${w.typeLabel})',
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    setState(() => _selectedWalletId = val);
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                if (_selectedType == 'transfer') ...[
                  SearchableSelectField<int>(
                    value: _selectedDestinationWalletId,
                    labelText: 'Rekening Tujuan Transfer',
                    searchHint: 'Cari rekening tujuan...',
                    prefixIcon: Icons.swap_vert_rounded,
                    options: wallets
                        .where((w) => w.id != effectiveWalletId)
                        .map(
                          (w) => SearchableSelectOption<int>(
                            value: w.id,
                            label: '${w.name} (${w.typeLabel})',
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      setState(() => _selectedDestinationWalletId = val);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                ] else ...[
                  SearchableSelectField<int>(
                    value: effectiveCategoryId,
                    labelText: 'Kategori',
                    searchHint: 'Cari kategori...',
                    prefixIcon: Icons.category_outlined,
                    options: filteredCategories
                        .map(
                          (c) => SearchableSelectOption<int>(
                            value: c.id,
                            label: c.name,
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      setState(() => _selectedCategoryId = val);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                TextFormField(
                  key: const Key('tx_description_field'),
                  controller: _descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Judul / Deskripsi Singkat',
                    prefixIcon: Icon(Icons.edit_note_rounded),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (!ref.watch(isOfflineBuildProvider)) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _selectedVisibility,
                    decoration: const InputDecoration(
                      labelText: 'Visibilitas Transaksi',
                      prefixIcon: Icon(Icons.visibility_outlined),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'shared',
                        child: Text('Bersama Keluarga (Shared)'),
                      ),
                      DropdownMenuItem(
                        value: 'private',
                        child: Text('Pribadi (Private - Hanya Anda & Owner)'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedVisibility = val);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                Container(
                  decoration: BoxDecoration(
                    color: AppColors.surfaceOf(context),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    border: Border.all(color: AppColors.borderOf(context)),
                  ),
                  child: ListTile(
                    leading: const Icon(Icons.calendar_today_outlined),
                    title: const Text('Tanggal Transaksi'),
                    subtitle: Text(
                      _selectedDate.toIso8601String().substring(0, 10),
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                        );
                        if (picked != null) {
                          setState(() => _selectedDate = picked);
                        }
                      },
                      child: const Text('Ubah'),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Catatan Tambahan (Opsional)',
                  ),
                ),
                if (!kIsWeb) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surfaceOf(context),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                      border: Border.all(color: AppColors.borderOf(context)),
                    ),
                    child: ListTile(
                      leading: const Icon(Icons.receipt_outlined),
                      title: Text(
                        _pickedReceipt == null
                            ? 'Lampirkan Foto Struk (Opsional)'
                            : 'Struk dipilih: ${_pickedReceipt!.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: _pickedReceipt != null
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () =>
                                  setState(() => _pickedReceipt = null),
                            )
                          : TextButton(
                              onPressed: () async {
                                final picker = ImagePicker();
                                final file = await picker.pickImage(
                                  source: ImageSource.gallery,
                                  imageQuality: 80,
                                );
                                if (file != null && mounted) {
                                  setState(() => _pickedReceipt = file);
                                }
                              },
                              child: const Text('Pilih'),
                            ),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                PrimaryButton(
                  key: const Key('tx_submit_button'),
                  label: 'Simpan Transaksi',
                  icon: Icons.check_circle_outline_rounded,
                  isLoading: _isSubmitting,
                  onPressed: _isSubmitting
                      ? null
                      : () => _submit(wallets, allCategories),
                ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TxTypePill extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color activeColor;
  final bool selected;
  final VoidCallback onTap;

  const _TxTypePill({
    required this.label,
    required this.icon,
    required this.activeColor,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected
                    ? Colors.white
                    : theme.textTheme.bodyMedium?.color,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected
                      ? Colors.white
                      : theme.textTheme.bodyMedium?.color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
