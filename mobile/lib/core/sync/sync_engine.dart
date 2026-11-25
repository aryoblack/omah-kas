import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../database/app_database.dart';
import '../network/api_client.dart';
import '../security/secure_storage_service.dart';

class SyncCycleReport {
  final int pushedCount;
  final int pulledCount;
  final int conflictCount;
  final int failedCount;
  final int latestCursor;

  const SyncCycleReport({
    this.pushedCount = 0,
    this.pulledCount = 0,
    this.conflictCount = 0,
    this.failedCount = 0,
    this.latestCursor = 0,
  });
}

class SyncEngine {
  final ApiClient apiClient;
  final AppDatabase localDb;
  final SecureStorageDataSource secureStorage;

  const SyncEngine({
    required this.apiClient,
    required this.localDb,
    required this.secureStorage,
  });

  /// Register the current device with the backend `/api/v1/sync/register-device` endpoint.
  Future<void> registerDevice(int familyId) async {
    final deviceId = await secureStorage.getOrCreateDeviceId();
    await apiClient.post(
      '/sync/register-device',
      data: {
        'device_identifier': deviceId,
        'device_name': 'Family Finance Mobile',
        'platform': 'android',
      },
    );
  }

  /// Perform a full synchronization cycle:
  /// 1. Recover any operations interrupted in 'syncing' state on app restart.
  /// 2. Push ready operations from `sync_outbox` to `/api/v1/sync/push`.
  /// 3. Handle applied, conflict, rejected, or network retry (exponential backoff).
  /// 4. Pull incremental server operations from `/api/v1/sync/pull` since `last_server_cursor`.
  /// 5. Apply upserts and tombstones (`delete`) to local SQLite.
  /// 6. Acknowledge the new cursor via `/api/v1/sync/acknowledge`.
  Future<SyncCycleReport> synchronize(
    int familyId, {
    DateTime? nowOverride,
  }) async {
    await localDb.recoverInterruptedSyncOperations(familyId);
    final deviceId = await secureStorage.getOrCreateDeviceId();

    int pushed = 0;
    int conflicts = 0;
    int failed = 0;

    // 1. Push ready outbox operations
    final readyOps = await localDb.getReadyOutboxOperations(
      familyId,
      nowOverride: nowOverride,
    );

    if (readyOps.isNotEmpty) {
      final operationsPayload = readyOps.map((row) {
        final decodedPayload = jsonDecode(
          (row['payload_json'] ?? '{}').toString(),
        ) as Map<String, dynamic>;

        return <String, dynamic>{
          'operation_uuid': row['operation_uuid'].toString(),
          'entity_type': row['entity_type'].toString(),
          'entity_uuid': row['entity_uuid'].toString(),
          'action': row['action'].toString(),
          'base_revision': (row['base_revision'] as int?) ?? 0,
          'payload': decodedPayload,
        };
      }).toList();

      try {
        final pushResponse = await apiClient.post(
          '/sync/push',
          data: {
            'device_identifier': deviceId,
            'operations': operationsPayload,
          },
        );

        final data = pushResponse['data'] as Map<String, dynamic>;
        final resultsRaw = data['results'];
        final resultsByOpUuid = <String, Map<String, dynamic>>{};

        if (resultsRaw is List) {
          for (final item in resultsRaw.whereType<Map<String, dynamic>>()) {
            resultsByOpUuid[item['operation_uuid'].toString()] = item;
          }
        }

        for (final row in readyOps) {
          final opUuid = row['operation_uuid'].toString();
          final entityType = row['entity_type'].toString();
          final entityUuid = row['entity_uuid'].toString();
          final localPayload = jsonDecode(
            (row['payload_json'] ?? '{}').toString(),
          ) as Map<String, dynamic>;
          final res = resultsByOpUuid[opUuid];

          if (res == null) {
            continue;
          }

          final status = (res['status'] ?? '').toString();
          if (status == 'applied') {
            pushed++;
            final serverRecord = res['server_record'];
            if (serverRecord is Map<String, dynamic>) {
              await _applyServerRecordToLocal(
                familyId: familyId,
                entityType: entityType,
                record: {...serverRecord, 'sync_status': 'synced'},
              );
            }
            await localDb.markOutboxOperationSynced(opUuid);
          } else if (status == 'conflict') {
            conflicts++;
            final serverRecord =
                (res['server_record'] as Map<String, dynamic>?) ??
                <String, dynamic>{};
            await localDb.saveSyncConflict(
              conflictUuid: const Uuid().v7(),
              operationUuid: opUuid,
              familyId: familyId,
              entityType: entityType,
              entityUuid: entityUuid,
              baseRevision: (res['base_revision'] as int?) ??
                  ((row['base_revision'] as int?) ?? 0),
              serverRevision: (res['server_revision'] as int?) ?? 1,
              localPayload: localPayload,
              serverPayload: serverRecord,
              conflictReason: res['conflict_reason'] as String?,
            );
          } else if (status == 'rejected') {
            failed++;
            await localDb.markOutboxOperationRejected(
              operationUuid: opUuid,
              errorMessage:
                  (res['message'] as String?) ?? 'Operasi ditolak oleh server.',
            );
          }
        }
      } catch (e) {
        // Network disconnection or 5xx error: schedule exponential backoff retry for all readyOps
        for (final row in readyOps) {
          failed++;
          await localDb.scheduleOutboxRetry(
            operationUuid: row['operation_uuid'].toString(),
            errorMessage: e.toString(),
            nowOverride: nowOverride,
          );
        }
        final currentCursor = await localDb.getLastServerCursor(familyId);
        return SyncCycleReport(
          pushedCount: pushed,
          pulledCount: 0,
          conflictCount: conflicts,
          failedCount: failed,
          latestCursor: currentCursor,
        );
      }
    }

    // 2. Pull incremental changes from server using monotonic cursor
    int pulled = 0;
    int currentCursor = await localDb.getLastServerCursor(familyId);
    bool hasMore = true;

    while (hasMore) {
      final pullResponse = await apiClient.get(
        '/sync/pull',
        queryParameters: {
          'after_cursor': currentCursor,
          'limit': 100,
          'device_identifier': deviceId,
        },
      );

      final pullData = pullResponse['data'] as Map<String, dynamic>;
      final opsRaw = pullData['operations'];
      final nextCursor = (pullData['next_cursor'] as int?) ?? currentCursor;
      hasMore = pullData['has_more'] == true;

      if (opsRaw is List) {
        for (final op in opsRaw.whereType<Map<String, dynamic>>()) {
          final entityType = (op['entity_type'] ?? '').toString();
          final entityUuid = (op['entity_uuid'] ?? '').toString();
          final action = (op['action'] ?? 'upsert').toString();
          final payload =
              (op['payload'] as Map<String, dynamic>?) ?? <String, dynamic>{};

          // Do not overwrite an entity if it currently has a pending local outbox mutation
          final hasPendingLocal =
              await localDb.hasPendingOutboxForEntity(entityUuid);
          if (hasPendingLocal) {
            continue;
          }

          if (action == 'delete') {
            await _applyTombstoneToLocal(
              entityType: entityType,
              entityUuid: entityUuid,
            );
          } else {
            await _applyServerRecordToLocal(
              familyId: familyId,
              entityType: entityType,
              record: {...payload, 'sync_status': 'synced'},
            );
          }
          pulled++;
        }
      }

      if (nextCursor > currentCursor) {
        currentCursor = nextCursor;
        await localDb.saveLastServerCursor(
          familyId: familyId,
          deviceUuid: deviceId,
          cursor: currentCursor,
        );
        await apiClient.post(
          '/sync/acknowledge',
          data: {
            'device_identifier': deviceId,
            'last_acknowledged_cursor': currentCursor,
          },
        );
      } else {
        hasMore = false;
      }
    }

    return SyncCycleReport(
      pushedCount: pushed,
      pulledCount: pulled,
      conflictCount: conflicts,
      failedCount: failed,
      latestCursor: currentCursor,
    );
  }

  /// Resolve a conflict by accepting the authoritative server version.
  Future<void> resolveConflictAcceptServer({
    required int familyId,
    required Map<String, dynamic> conflictRow,
  }) async {
    final conflictUuid = conflictRow['conflict_uuid'].toString();
    final operationUuid = conflictRow['operation_uuid'].toString();
    final entityType = conflictRow['entity_type'].toString();
    final serverPayload = jsonDecode(
      (conflictRow['server_payload_json'] ?? '{}').toString(),
    ) as Map<String, dynamic>;

    await _applyServerRecordToLocal(
      familyId: familyId,
      entityType: entityType,
      record: {...serverPayload, 'sync_status': 'synced'},
    );
    await localDb.markConflictResolved(conflictUuid, operationUuid);
  }

  /// Resolve a conflict by applying the local device version on top of `server_revision`.
  Future<void> resolveConflictKeepLocal({
    required int familyId,
    required Map<String, dynamic> conflictRow,
  }) async {
    final conflictUuid = conflictRow['conflict_uuid'].toString();
    final oldOperationUuid = conflictRow['operation_uuid'].toString();
    final entityType = conflictRow['entity_type'].toString();
    final entityUuid = conflictRow['entity_uuid'].toString();
    final serverRevision = (conflictRow['server_revision'] as int?) ?? 1;
    final localPayload = jsonDecode(
      (conflictRow['local_payload_json'] ?? '{}').toString(),
    ) as Map<String, dynamic>;

    final deviceId = await secureStorage.getOrCreateDeviceId();
    final newOperationUuid = const Uuid().v7();

    final pushResp = await apiClient.post(
      '/sync/push',
      data: {
        'device_identifier': deviceId,
        'operations': [
          {
            'operation_uuid': newOperationUuid,
            'entity_type': entityType,
            'entity_uuid': entityUuid,
            'action': 'upsert',
            'base_revision': serverRevision,
            'force_overwrite': true,
            'payload': localPayload,
          },
        ],
      },
    );

    final results =
        (pushResp['data'] as Map<String, dynamic>?)?['results'] as List?;
    if (results != null && results.isNotEmpty) {
      final first = results.first as Map<String, dynamic>;
      if (first['status'] == 'applied' &&
          first['server_record'] is Map<String, dynamic>) {
        await _applyServerRecordToLocal(
          familyId: familyId,
          entityType: entityType,
          record: {
            ...(first['server_record'] as Map<String, dynamic>),
            'sync_status': 'synced',
          },
        );
      }
    }

    await localDb.markConflictResolved(conflictUuid, oldOperationUuid);
  }

  /// Full Bootstrap Resynchronization from `/api/v1/sync/bootstrap`.
  Future<int> bootstrapFullResync(int familyId) async {
    await localDb.clearFamilyLocalData(familyId);
    final deviceId = await secureStorage.getOrCreateDeviceId();
    final response = await apiClient.get(
      '/sync/bootstrap',
      queryParameters: {'device_identifier': deviceId},
    );

    final data = response['data'] as Map<String, dynamic>;
    final cursor = (data['bootstrap_cursor'] as int?) ?? 0;

    final wallets = data['wallets'];
    if (wallets is List) {
      for (final w in wallets.whereType<Map<String, dynamic>>()) {
        await localDb.upsertWallet({...w, 'family_id': familyId});
      }
    }

    final categories = data['categories'];
    if (categories is List) {
      for (final c in categories.whereType<Map<String, dynamic>>()) {
        await localDb.upsertCategory({...c, 'family_id': familyId});
      }
    }

    final transactions = data['transactions'];
    if (transactions is List) {
      for (final tx in transactions.whereType<Map<String, dynamic>>()) {
        await localDb.upsertTransaction({...tx, 'family_id': familyId});
      }
    }

    final budgets = data['budgets'];
    if (budgets is List) {
      for (final b in budgets.whereType<Map<String, dynamic>>()) {
        await localDb.upsertBudget({...b, 'family_id': familyId});
      }
    }

    await localDb.saveLastServerCursor(
      familyId: familyId,
      deviceUuid: deviceId,
      cursor: cursor,
    );

    return cursor;
  }

  Future<void> _applyServerRecordToLocal({
    required int familyId,
    required String entityType,
    required Map<String, dynamic> record,
  }) async {
    final enriched = {...record, 'family_id': familyId};
    switch (entityType) {
      case 'transaction':
        await localDb.upsertTransaction(enriched);
        break;
      case 'wallet':
        await localDb.upsertWallet(enriched);
        break;
      case 'category':
        await localDb.upsertCategory(enriched);
        break;
      case 'budget':
        await localDb.upsertBudget(enriched);
        break;
    }
  }

  Future<void> _applyTombstoneToLocal({
    required String entityType,
    required String entityUuid,
  }) async {
    if (entityType == 'transaction') {
      await localDb.deleteLocalTransaction(entityUuid);
    }
  }
}

final syncEngineProvider = Provider<SyncEngine>((ref) {
  return SyncEngine(
    apiClient: ref.watch(apiClientProvider),
    localDb: ref.watch(appDatabaseProvider),
    secureStorage: ref.watch(secureStorageProvider),
  );
});
