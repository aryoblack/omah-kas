class TransactionEntity {
  final int id;
  final String uuid;
  final int familyId;
  final int walletId;
  final String? walletName;
  final int? destinationWalletId;
  final String? destinationWalletName;
  final int? categoryId;
  final String? categoryName;
  final String? categoryIcon;
  final String? categoryColor;
  final String type; // income, expense, transfer
  final String visibility; // shared, private
  final String amount;
  final String transactionDate;
  final String? description;
  final String? notes;
  final String? referenceNumber;
  final int revision;
  final String syncStatus;
  final List<Map<String, dynamic>> walletEntries;

  const TransactionEntity({
    required this.id,
    required this.uuid,
    required this.familyId,
    required this.walletId,
    this.walletName,
    this.destinationWalletId,
    this.destinationWalletName,
    this.categoryId,
    this.categoryName,
    this.categoryIcon,
    this.categoryColor,
    required this.type,
    this.visibility = 'shared',
    required this.amount,
    required this.transactionDate,
    this.description,
    this.notes,
    this.referenceNumber,
    this.revision = 1,
    this.syncStatus = 'synced',
    this.walletEntries = const [],
  });

  String get displayTitle {
    if (description != null && description!.trim().isNotEmpty) {
      return description!.trim();
    }
    if (type == 'transfer') {
      return 'Transfer Antar Rekening';
    }
    if (categoryName != null && categoryName!.isNotEmpty) {
      return categoryName!;
    }
    return type == 'income' ? 'Pemasukan' : 'Pengeluaran';
  }

  String get displaySubtitle {
    final parts = <String>[];
    if (type == 'transfer') {
      final from = walletName ?? 'Rekening Asal';
      final to = destinationWalletName ?? 'Rekening Tujuan';
      parts.add('$from → $to');
    } else {
      if (categoryName != null && categoryName!.isNotEmpty) {
        parts.add(categoryName!);
      }
      if (walletName != null && walletName!.isNotEmpty) {
        parts.add(walletName!);
      }
    }
    if (transactionDate.length >= 10) {
      parts.add(transactionDate.substring(0, 10));
    }
    return parts.join(' • ');
  }

  factory TransactionEntity.fromJson(Map<String, dynamic> json) {
    final walletMap = json['wallet'] is Map<String, dynamic>
        ? json['wallet'] as Map<String, dynamic>
        : null;
    final destMap = json['destination_wallet'] is Map<String, dynamic>
        ? json['destination_wallet'] as Map<String, dynamic>
        : null;
    final catMap = json['category'] is Map<String, dynamic>
        ? json['category'] as Map<String, dynamic>
        : null;
    final entriesRaw = json['wallet_entries'];

    return TransactionEntity(
      id: (json['id'] as int?) ?? (json['server_id'] as int?) ?? 0,
      uuid: (json['uuid'] ?? '').toString(),
      familyId: (json['family_id'] as int?) ?? 0,
      walletId: (json['wallet_id'] as int?) ?? 0,
      walletName:
          (json['wallet_name'] as String?) ?? (walletMap?['name'] as String?),
      destinationWalletId: json['destination_wallet_id'] as int?,
      destinationWalletName: (json['destination_wallet_name'] as String?) ??
          (destMap?['name'] as String?),
      categoryId: json['category_id'] as int?,
      categoryName:
          (json['category_name'] as String?) ?? (catMap?['name'] as String?),
      categoryIcon:
          (json['category_icon'] as String?) ?? (catMap?['icon'] as String?),
      categoryColor:
          (json['category_color'] as String?) ?? (catMap?['color'] as String?),
      type: (json['type'] ?? 'expense').toString(),
      visibility: (json['visibility'] ?? 'shared').toString(),
      amount: (json['amount'] ?? '0.00').toString(),
      transactionDate: (json['transaction_date'] ?? '').toString(),
      description: json['description'] as String?,
      notes: json['notes'] as String?,
      referenceNumber: json['reference_number'] as String?,
      revision: (json['revision'] as int?) ?? 1,
      syncStatus: (json['sync_status'] ?? 'synced').toString(),
      walletEntries: entriesRaw is List
          ? entriesRaw.whereType<Map<String, dynamic>>().toList()
          : const [],
    );
  }
}
