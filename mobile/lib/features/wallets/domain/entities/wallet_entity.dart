class WalletEntity {
  final int id;
  final String uuid;
  final int familyId;
  final String name;
  final String type;
  final String typeLabel;
  final String visibility;
  final String currencyCode;
  final String? accountNumber;
  final String? institutionName;
  final String initialBalance;
  final String cachedBalance;
  final String? color;
  final String? icon;
  final bool isExcludedFromTotal;
  final bool isArchived;
  final int revision;

  const WalletEntity({
    required this.id,
    required this.uuid,
    required this.familyId,
    required this.name,
    required this.type,
    required this.typeLabel,
    this.visibility = 'shared',
    this.currencyCode = 'IDR',
    this.accountNumber,
    this.institutionName,
    this.initialBalance = '0.00',
    this.cachedBalance = '0.00',
    this.color,
    this.icon,
    this.isExcludedFromTotal = false,
    this.isArchived = false,
    this.revision = 1,
  });

  factory WalletEntity.fromJson(Map<String, dynamic> json) {
    final rawType = (json['type'] ?? 'cash').toString();
    return WalletEntity(
      id: (json['id'] as int?) ?? (json['server_id'] as int?) ?? 0,
      uuid: (json['uuid'] ?? '').toString(),
      familyId: (json['family_id'] as int?) ?? 0,
      name: (json['name'] ?? '').toString(),
      type: rawType,
      typeLabel: (json['type_label'] as String?) ?? _mapTypeLabel(rawType),
      visibility: (json['visibility'] ?? 'shared').toString(),
      currencyCode: (json['currency_code'] ?? 'IDR').toString(),
      accountNumber: json['account_number'] as String?,
      institutionName: json['institution_name'] as String?,
      initialBalance: (json['initial_balance'] ?? '0.00').toString(),
      cachedBalance:
          (json['cached_balance'] ?? json['balance'] ?? '0.00').toString(),
      color: json['color'] as String?,
      icon: json['icon'] as String?,
      isExcludedFromTotal: json['is_excluded_from_total'] == true ||
          json['is_excluded_from_total'] == 1,
      isArchived: json['is_archived'] == true || json['is_archived'] == 1,
      revision: (json['revision'] as int?) ?? 1,
    );
  }

  static String _mapTypeLabel(String type) {
    switch (type) {
      case 'bank':
        return 'Rekening Bank';
      case 'e-wallet':
        return 'Dompet Digital (E-Wallet)';
      case 'savings':
        return 'Tabungan';
      case 'other':
        return 'Lainnya';
      default:
        return 'Tunai';
    }
  }
}

class CategoryEntity {
  final int id;
  final String uuid;
  final int familyId;
  final String name;
  final String type; // income, expense
  final String? icon;
  final String? color;
  final bool isSystem;
  final int sortOrder;

  const CategoryEntity({
    required this.id,
    required this.uuid,
    required this.familyId,
    required this.name,
    required this.type,
    this.icon,
    this.color,
    this.isSystem = false,
    this.sortOrder = 0,
  });

  factory CategoryEntity.fromJson(Map<String, dynamic> json) {
    return CategoryEntity(
      id: (json['id'] as int?) ?? (json['server_id'] as int?) ?? 0,
      uuid: (json['uuid'] ?? '').toString(),
      familyId: (json['family_id'] as int?) ?? 0,
      name: (json['name'] ?? '').toString(),
      type: (json['type'] ?? 'expense').toString(),
      icon: json['icon'] as String?,
      color: json['color'] as String?,
      isSystem: json['is_system'] == true || json['is_system'] == 1,
      sortOrder: (json['sort_order'] as int?) ?? 0,
    );
  }
}
