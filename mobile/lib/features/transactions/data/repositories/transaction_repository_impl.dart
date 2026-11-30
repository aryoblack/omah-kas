import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/network/api_client.dart';
import '../../domain/entities/transaction_entity.dart';

class TransactionRepository {
  final ApiClient apiClient;
  final AppDatabase localDb;
  final bool offlineBuild;
  final Ref ref;

  const TransactionRepository({
    required this.apiClient,
    required this.localDb,
    required this.offlineBuild,
    required this.ref,
  });

  Future<List<TransactionEntity>> getTransactions({
    required int familyId,
    String? type,
    String? search,
    String? dateFrom,
    String? dateTo,
    int? walletId,
  }) async {
    ref.watch(offlineBuildProvider);
    try {
      if (offlineBuild) throw StateError('offline mode');
      final response = await apiClient.get(
        '/transactions',
        queryParameters: {
          'per_page': 50,
          if (type != null && type.isNotEmpty) 'type': type,
          if (search != null && search.trim().isNotEmpty)
            'search': search.trim(),
          if (dateFrom != null && dateFrom.isNotEmpty) 'date_from': dateFrom,
          if (dateTo != null && dateTo.isNotEmpty) 'date_to': dateTo,
          if (walletId != null) 'wallet_id': walletId,
        },
      );
      final rawList = response['data'];
      if (rawList is List) {
        final items = <TransactionEntity>[];
        for (final raw in rawList) {
          if (raw is Map<String, dynamic>) {
            await localDb.upsertTransaction(raw);
            items.add(TransactionEntity.fromJson(raw));
          }
        }
        return items;
      }
    } catch (_) {
      // Offline fallback to local SQLite
    }

    final localRows = await localDb.getTransactionsByFamily(
      familyId,
      type: type,
    );
    return localRows.map(TransactionEntity.fromJson).toList();
  }

  Future<TransactionEntity> getTransactionDetail(String uuid) async {
    ref.watch(offlineBuildProvider);
    if (offlineBuild) {
      final local = await localDb.getTransactionByUuid(uuid);
      if (local == null) throw StateError('Transaksi tidak ditemukan.');
      return TransactionEntity.fromJson(local);
    }
    final response = await apiClient.get('/transactions/$uuid');
    final data = response['data'] as Map<String, dynamic>;
    await localDb.upsertTransaction(data);
    return TransactionEntity.fromJson(data);
  }

  Future<TransactionEntity> createTransaction({
    required int familyId,
    required String type,
    required int walletId,
    String? walletName,
    int? destinationWalletId,
    String? destinationWalletName,
    int? categoryId,
    String? categoryName,
    required String amountDecimal,
    required String transactionDate,
    String visibility = 'shared',
    String? description,
    String? notes,
  }) async {
    ref.watch(offlineBuildProvider);
    final isOffline = offlineBuild;
    final txUuid = const Uuid().v7();
    final txId = offlineBuild ? txUuid.hashCode.abs() : null;
    final payload = <String, dynamic>{
      'uuid': txUuid,
      'type': type,
      'visibility': visibility,
      'wallet_id': walletId,
      if (type == 'transfer' && destinationWalletId != null)
        'destination_wallet_id': destinationWalletId,
      if (type != 'transfer' && categoryId != null) 'category_id': categoryId,
      'amount': amountDecimal,
      'transaction_date': transactionDate,
      if (description != null && description.trim().isNotEmpty)
        'description': description.trim(),
      if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
    };

    // 1. Local-first save to SQLite so offline writes are immediately persisted and wallet balance is projected
    final optimisticRecord = <String, dynamic>{
      ...payload,
      if (txId != null) 'id': txId,
      if (txId != null) 'server_id': txId,
      'family_id': familyId,
      'wallet_name': walletName,
      'destination_wallet_name': destinationWalletName,
      'category_name': categoryName,
      'sync_status': offlineBuild ? 'local' : 'pending',
      'revision': 1,
    };
    await localDb.upsertTransaction(optimisticRecord);
    await localDb.applyLocalWalletBalanceDelta(
      familyId: familyId,
      walletId: walletId,
      type: type,
      amountDecimal: amountDecimal,
      destinationWalletId: destinationWalletId,
    );

    if (isOffline) {
      return TransactionEntity.fromJson(optimisticRecord);
    }
    try {
      final endpoint =
          type == 'transfer' ? '/transactions/transfer' : '/transactions';
      final response = await apiClient.post(endpoint, data: payload);
      final serverData = response['data'] as Map<String, dynamic>;
      await localDb.upsertTransaction({
        ...serverData,
        'sync_status': 'synced',
      });
      return TransactionEntity.fromJson(serverData);
    } catch (_) {
      // Queue in sync_outbox when offline
      await localDb.enqueueSyncOperation(
        operationUuid: const Uuid().v7(),
        familyId: familyId,
        entityType: 'transaction',
        entityUuid: txUuid,
        action: 'upsert',
        payload: payload,
      );
      return TransactionEntity.fromJson(optimisticRecord);
    }
  }

  Future<TransactionEntity> updateTransaction({
    required String uuid,
    required int walletId,
    int? destinationWalletId,
    int? categoryId,
    required String type,
    required String amountDecimal,
    required String visibility,
    String? description,
    String? notes,
  }) async {
    ref.watch(offlineBuildProvider);
    final payload = <String, dynamic>{
      'type': type,
      'visibility': visibility,
      'wallet_id': walletId,
      if (type == 'transfer' && destinationWalletId != null)
        'destination_wallet_id': destinationWalletId,
      if (type != 'transfer' && categoryId != null) 'category_id': categoryId,
      'amount': amountDecimal,
      'description': description?.trim(),
      'notes': notes?.trim(),
    };

    if (offlineBuild) {
      final local = await localDb.getTransactionByUuid(uuid);
      if (local == null) throw StateError('Transaksi tidak ditemukan.');
      await localDb.reverseLocalWalletBalanceDelta(
        familyId: (local['family_id'] as int?) ?? 1,
        walletId: (local['wallet_id'] as int?) ?? walletId,
        type: local['type'].toString(),
        amountDecimal: local['amount'].toString(),
        destinationWalletId: local['destination_wallet_id'] as int?,
      );
      await localDb.applyLocalWalletBalanceDelta(
        familyId: (local['family_id'] as int?) ?? 1,
        walletId: walletId,
        type: type,
        amountDecimal: amountDecimal,
        destinationWalletId: destinationWalletId,
      );
      final updated = {
        ...local, ...payload, 'uuid': uuid, 'family_id': local['family_id'],
        'sync_status': 'local',
      };
      await localDb.upsertTransaction(updated);
      return TransactionEntity.fromJson(updated);
    }

    final response = await apiClient.put('/transactions/$uuid', data: payload);
    final serverData = response['data'] as Map<String, dynamic>;
    await localDb.upsertTransaction(serverData);
    return TransactionEntity.fromJson(serverData);
  }

  Future<void> deleteTransaction(String uuid) async {
    ref.watch(offlineBuildProvider);
    if (offlineBuild) {
      await localDb.deleteLocalTransaction(uuid);
      return;
    }
    await apiClient.delete('/transactions/$uuid');
    await localDb.deleteLocalTransaction(uuid);
  }

  Future<Map<String, dynamic>> uploadAttachment({
    required String transactionUuid,
    required String filePath,
  }) async {
    final response = await apiClient.postMultipart(
      '/transactions/$transactionUuid/attachments',
      fieldName: 'file',
      filePath: filePath,
    );
    return (response['data'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  }
}

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  return TransactionRepository(
    apiClient: ref.watch(apiClientProvider),
    localDb: ref.watch(appDatabaseProvider),
    offlineBuild: ref.watch(isOfflineBuildProvider),
    ref: ref,
  );
});
