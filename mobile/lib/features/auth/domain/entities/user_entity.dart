class FamilySummaryEntity {
  final int id;
  final String uuid;
  final String name;
  final String currencyCode;
  final String timezone;
  final String roleSlug;
  final List<String> effectivePermissions;

  const FamilySummaryEntity({
    required this.id,
    required this.uuid,
    required this.name,
    this.currencyCode = 'IDR',
    this.timezone = 'Asia/Jakarta',
    this.roleSlug = 'owner',
    this.effectivePermissions = const [],
  });

  factory FamilySummaryEntity.fromMembershipJson(Map<String, dynamic> json) {
    final familyMap =
        (json['family'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final permsRaw = json['effective_permissions'];
    return FamilySummaryEntity(
      id: (familyMap['id'] as int?) ?? (json['family_id'] as int?) ?? 0,
      uuid: (familyMap['uuid'] as String?) ?? '',
      name: (familyMap['name'] as String?) ?? 'Keluarga',
      currencyCode: (familyMap['currency_code'] as String?) ?? 'IDR',
      timezone: (familyMap['timezone'] as String?) ?? 'Asia/Jakarta',
      roleSlug: (json['role_slug'] as String?) ?? 'member',
      effectivePermissions: permsRaw is List
          ? permsRaw.map((e) => e.toString()).toList()
          : const [],
    );
  }

  factory FamilySummaryEntity.fromFamilyJson(Map<String, dynamic> json) {
    final myMem = json['my_membership'] as Map<String, dynamic>?;
    final permsRaw = myMem?['effective_permissions'];
    return FamilySummaryEntity(
      id: (json['id'] as int?) ?? 0,
      uuid: (json['uuid'] as String?) ?? '',
      name: (json['name'] as String?) ?? 'Keluarga',
      currencyCode: (json['currency_code'] as String?) ?? 'IDR',
      timezone: (json['timezone'] as String?) ?? 'Asia/Jakarta',
      roleSlug: (myMem?['role_slug'] as String?) ?? 'owner',
      effectivePermissions: permsRaw is List
          ? permsRaw.map((e) => e.toString()).toList()
          : const [],
    );
  }
}

class UserEntity {
  final int id;
  final String uuid;
  final String name;
  final String email;
  final String? phone;
  final int? defaultFamilyId;
  final String locale;
  final String timezone;
  final List<FamilySummaryEntity> families;

  const UserEntity({
    required this.id,
    required this.uuid,
    required this.name,
    required this.email,
    this.phone,
    this.defaultFamilyId,
    this.locale = 'id',
    this.timezone = 'Asia/Jakarta',
    this.families = const [],
  });

  FamilySummaryEntity? get activeFamily {
    if (families.isEmpty) {
      return null;
    }
    if (defaultFamilyId != null) {
      for (final f in families) {
        if (f.id == defaultFamilyId) {
          return f;
        }
      }
    }
    return families.first;
  }

  factory UserEntity.fromJson(Map<String, dynamic> json) {
    final membershipsRaw = json['memberships'];
    final parsedFamilies = <FamilySummaryEntity>[];
    if (membershipsRaw is List) {
      for (final item in membershipsRaw) {
        if (item is Map<String, dynamic>) {
          parsedFamilies.add(FamilySummaryEntity.fromMembershipJson(item));
        }
      }
    } else if (json['default_family'] is Map<String, dynamic>) {
      parsedFamilies.add(
        FamilySummaryEntity.fromFamilyJson(
          json['default_family'] as Map<String, dynamic>,
        ),
      );
    }

    return UserEntity(
      id: (json['id'] as int?) ?? 0,
      uuid: (json['uuid'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      phone: json['phone'] as String?,
      defaultFamilyId: json['default_family_id'] as int?,
      locale: (json['locale'] as String?) ?? 'id',
      timezone: (json['timezone'] as String?) ?? 'Asia/Jakarta',
      families: parsedFamilies,
    );
  }
}
