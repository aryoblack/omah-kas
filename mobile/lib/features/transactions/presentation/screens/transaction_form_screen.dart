import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../dashboard/presentation/screens/dashboard_screen.dart';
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

      await ref.read(transactionRepositoryProvider).createTransaction(
            familyId: family.id,
            type: _selectedType,
            visibility: _selectedVisibility,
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

      ref.invalidate(dashboardSummaryProvider);
      ref.invalidate(transactionsListProvider);
      ref.invalidate(walletsListProvider);

      if (!mounted) {
        return;
      }

      _amountController.clear();
      _descriptionController.clear();
      _notesController.clear();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Transaksi berhasil disimpan ke buku besar.'),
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
        child: SingleChildScrollView(
          padding: AppSpacing.screenPadding,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'expense',
                      label: Text('Pengeluaran'),
                      icon: Icon(Icons.arrow_upward_rounded),
                    ),
                    ButtonSegment(
                      value: 'income',
                      label: Text('Pemasukan'),
                      icon: Icon(Icons.arrow_downward_rounded),
                    ),
                    ButtonSegment(
                      value: 'transfer',
                      label: Text('Transfer'),
                      icon: Icon(Icons.swap_horiz_rounded),
                    ),
                  ],
                  selected: {_selectedType},
                  onSelectionChanged: (sel) {
                    setState(() {
                      _selectedType = sel.first;
                      _selectedCategoryId = null;
                    });
                  },
                ),
                const SizedBox(height: AppSpacing.lg),
                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.expenseSoft,
                      borderRadius: BorderRadius.circular(12),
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
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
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
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<int>(
                  initialValue: effectiveWalletId,
                  decoration: InputDecoration(
                    labelText: _selectedType == 'transfer'
                        ? 'Rekening Asal (Debit)'
                        : (_selectedType == 'income'
                            ? 'Rekening Tujuan (Credit)'
                            : 'Rekening Sumber (Debit)'),
                    prefixIcon:
                        const Icon(Icons.account_balance_wallet_outlined),
                  ),
                  items: wallets
                      .map(
                        (w) => DropdownMenuItem<int>(
                          value: w.id,
                          child: Text('${w.name} (${w.typeLabel})'),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    setState(() => _selectedWalletId = val);
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                if (_selectedType == 'transfer') ...[
                  DropdownButtonFormField<int>(
                    initialValue: _selectedDestinationWalletId,
                    decoration: const InputDecoration(
                      labelText: 'Rekening Tujuan Transfer (Credit)',
                      prefixIcon: Icon(Icons.swap_vert_rounded),
                    ),
                    items: wallets
                        .where((w) => w.id != effectiveWalletId)
                        .map(
                          (w) => DropdownMenuItem<int>(
                            value: w.id,
                            child: Text('${w.name} (${w.typeLabel})'),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      setState(() => _selectedDestinationWalletId = val);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                ] else ...[
                  DropdownButtonFormField<int>(
                    initialValue: effectiveCategoryId,
                    decoration: const InputDecoration(
                      labelText: 'Kategori',
                      prefixIcon: Icon(Icons.category_outlined),
                    ),
                    items: filteredCategories
                        .map(
                          (c) => DropdownMenuItem<int>(
                            value: c.id,
                            child: Text(c.name),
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
                ListTile(
                  contentPadding: EdgeInsets.zero,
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
                    child: const Text('Ubah Tanggal'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextFormField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Catatan Tambahan (Opsional)',
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                ElevatedButton.icon(
                  key: const Key('tx_submit_button'),
                  onPressed: _isSubmitting
                      ? null
                      : () => _submit(wallets, allCategories),
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  label: Text(
                    _isSubmitting ? 'Menyimpan...' : 'Simpan Transaksi',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
