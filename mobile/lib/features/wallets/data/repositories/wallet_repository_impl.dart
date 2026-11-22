import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/network/api_client.dart';
import '../../domain/entities/wallet_entity.dart';

class WalletAndCategoryRepository {
  final ApiClient apiClient;
  final AppDatabase localDb;

  const WalletAndCategoryRepository({
    required this.apiClient,
    required this.localDb,
  });

  Future<List<WalletEntity>> getWallets(int familyId) async {
    try {
      final response = await apiClient.get(
        '/wallets',
        queryParameters: {'per_page': 100},
      );
      final rawList = response['data'];
      if (rawList is List) {
        final wallets = <WalletEntity>[];
        for (final item in rawList) {
          if (item is Map<String, dynamic>) {
            await localDb.upsertWallet(item);
            wallets.add(WalletEntity.fromJson(item));
          }
        }
        return wallets;
      }
    } catch (_) {
      // Fallback to local Drift SQLite cache when offline
    }

    final localRows = await localDb.getWalletsByFamily(familyId);
    return localRows.map(WalletEntity.fromJson).toList();
  }

  Future<WalletEntity> createWallet({
    required int familyId,
    required String name,
    required String type,
    required String initialBalance,
    String visibility = 'shared',
    String? accountNumber,
    String? institutionName,
  }) async {
    final walletUuid = const Uuid().v7();
    final payload = {
      'uuid': walletUuid,
      'name': name.trim(),
      'type': type,
      'visibility': visibility,
      'initial_balance': initialBalance,
      if (accountNumber != null && accountNumber.trim().isNotEmpty)
        'account_number': accountNumber.trim(),
      if (institutionName != null && institutionName.trim().isNotEmpty)
        'institution_name': institutionName.trim(),
    };

    final response = await apiClient.post('/wallets', data: payload);
    final data = response['data'] as Map<String, dynamic>;
    await localDb.upsertWallet(data);
    return WalletEntity.fromJson(data);
  }

  Future<Map<String, dynamic>> getWalletBalanceSummary(String walletId) async {
    final response = await apiClient.get('/wallets/$walletId/balance');
    return (response['data'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  }

  Future<List<Map<String, dynamic>>> getWalletEntries(String walletId) async {
    final response = await apiClient.get(
      '/wallets/$walletId/entries',
      queryParameters: {'per_page': 50},
    );
    final raw = response['data'];
    if (raw is List) {
      return raw.whereType<Map<String, dynamic>>().toList();
    }
    return const [];
  }

  Future<List<CategoryEntity>> getCategories(
    int familyId, {
    String? type,
  }) async {
    try {
      final response = await apiClient.get(
        '/categories',
        queryParameters: {
          'per_page': 100,
          if (type != null && type.isNotEmpty) 'type': type,
        },
      );
      final rawList = response['data'];
      if (rawList is List) {
        final categories = <CategoryEntity>[];
        for (final item in rawList) {
          if (item is Map<String, dynamic>) {
            await localDb.upsertCategory(item);
            categories.add(CategoryEntity.fromJson(item));
          }
        }
        return categories;
      }
    } catch (_) {
      // Fallback to local Drift SQLite cache when offline
    }

    final localRows = await localDb.getCategoriesByFamily(
      familyId,
      type: type,
    );
    return localRows.map(CategoryEntity.fromJson).toList();
  }

  Future<CategoryEntity> createCategory({
    required int familyId,
    required String name,
    required String type,
  }) async {
    final response = await apiClient.post(
      '/categories',
      data: {
        'uuid': const Uuid().v7(),
        'name': name.trim(),
        'type': type,
      },
    );
    final data = response['data'] as Map<String, dynamic>;
    await localDb.upsertCategory(data);
    return CategoryEntity.fromJson(data);
  }
}

final walletAndCategoryRepositoryProvider =
    Provider<WalletAndCategoryRepository>((ref) {
  return WalletAndCategoryRepository(
    apiClient: ref.watch(apiClientProvider),
    localDb: ref.watch(appDatabaseProvider),
  );
});
