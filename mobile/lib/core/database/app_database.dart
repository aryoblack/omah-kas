import 'dart:convert';
import 'dart:math';
import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../utils/money_formatter.dart';

class AppDatabase extends GeneratedDatabase {
  AppDatabase([QueryExecutor? executor])
      : super(
          executor ??
              driftDatabase(
                name: 'family_finance_local',
                web: DriftWebOptions(
                  sqlite3Wasm: Uri.parse('sqlite3.wasm'),
                  driftWorker: Uri.parse('drift_worker.js'),
                ),
              ),
        );

  @override
  int get schemaVersion => 1;

  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await ensureInitialized();
        },
      );

  bool _initialized = false;

  Future<void> ensureInitialized() async {
    if (_initialized) {
      return;
    }

    await customStatement('''
      CREATE TABLE IF NOT EXISTS local_wallets (
        uuid TEXT PRIMARY KEY NOT NULL,
        server_id INTEGER,
        family_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        visibility TEXT NOT NULL DEFAULT 'shared',
        currency_code TEXT NOT NULL DEFAULT 'IDR',
        account_number TEXT,
        institution_name TEXT,
        initial_balance TEXT NOT NULL DEFAULT '0.00',
        cached_balance TEXT NOT NULL DEFAULT '0.00',
        color TEXT,
        icon TEXT,
        is_excluded_from_total INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0,
        revision INTEGER NOT NULL DEFAULT 1,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        updated_at TEXT NOT NULL
      )
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS local_categories (
        uuid TEXT PRIMARY KEY NOT NULL,
        server_id INTEGER,
        family_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        icon TEXT,
        color TEXT,
        is_system INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0,
        revision INTEGER NOT NULL DEFAULT 1,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        updated_at TEXT NOT NULL
      )
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS local_transactions (
        uuid TEXT PRIMARY KEY NOT NULL,
        server_id INTEGER,
        family_id INTEGER NOT NULL,
        wallet_id INTEGER NOT NULL,
        wallet_name TEXT,
        destination_wallet_id INTEGER,
        destination_wallet_name TEXT,
        category_id INTEGER,
        category_name TEXT,
        category_icon TEXT,
        category_color TEXT,
        type TEXT NOT NULL,
        visibility TEXT NOT NULL DEFAULT 'shared',
        amount TEXT NOT NULL,
        transaction_date TEXT NOT NULL,
        description TEXT,
        notes TEXT,
        revision INTEGER NOT NULL DEFAULT 1,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        updated_at TEXT NOT NULL
      )
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS local_budgets (
        uuid TEXT PRIMARY KEY NOT NULL,
        server_id INTEGER,
        family_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        period_year INTEGER NOT NULL,
        period_month INTEGER NOT NULL,
        total_amount TEXT NOT NULL DEFAULT '0.00',
        notes TEXT,
        details_json TEXT,
        revision INTEGER NOT NULL DEFAULT 1,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        updated_at TEXT NOT NULL
      )
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS sync_outbox (
        operation_uuid TEXT PRIMARY KEY NOT NULL,
        family_id INTEGER NOT NULL,
        entity_type TEXT NOT NULL,
        entity_uuid TEXT NOT NULL,
        action TEXT NOT NULL,
        base_revision INTEGER NOT NULL DEFAULT 0,
        payload_json TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        retry_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at TEXT,
        last_error TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS local_developer_feedback (
        uuid TEXT PRIMARY KEY NOT NULL,
        category TEXT NOT NULL,
        message TEXT NOT NULL,
        app_version TEXT,
        platform TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS sync_metadata (
        family_id INTEGER PRIMARY KEY NOT NULL,
        device_uuid TEXT NOT NULL,
        last_server_cursor INTEGER NOT NULL DEFAULT 0,
        last_synced_at TEXT
      )
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS sync_conflicts (
        conflict_uuid TEXT PRIMARY KEY NOT NULL,
        operation_uuid TEXT NOT NULL,
        family_id INTEGER NOT NULL,
        entity_type TEXT NOT NULL,
        entity_uuid TEXT NOT NULL,
        base_revision INTEGER NOT NULL DEFAULT 0,
        server_revision INTEGER NOT NULL DEFAULT 1,
        local_payload_json TEXT NOT NULL,
        server_payload_json TEXT NOT NULL,
        conflict_reason TEXT,
        status TEXT NOT NULL DEFAULT 'pending',
        detected_at TEXT NOT NULL,
        resolved_at TEXT
      )
    ''');

    _initialized = true;
  }

  Future<void> seedOfflineDefaults() async {
    await ensureInitialized();
    final existing = await getCategoriesByFamily(1);
    if (existing.any((category) => category['uuid'] == 'offline-category-0')) return;
    const defaults = <(String, String)>[
      ('Gaji', 'income'), ('Bonus', 'income'), ('Lainnya', 'income'),
      ('Makanan', 'expense'), ('Transportasi', 'expense'),
      ('Belanja', 'expense'), ('Tagihan', 'expense'), ('Kesehatan', 'expense'),
      ('Pendidikan', 'expense'), ('Lainnya', 'expense'),
    ];
    for (var i = 0; i < defaults.length; i++) {
      await upsertCategory({
        'uuid': 'offline-category-$i', 'family_id': 1,
        'name': defaults[i].$1, 'type': defaults[i].$2,
        'is_system': true, 'sort_order': i,
      });
    }
  }

  Future<int> nextOfflineId() async {
    await ensureInitialized();
    return DateTime.now().microsecondsSinceEpoch & 0x7fffffff;
  }

  /// Recover any operations interrupted in 'syncing' state when app was closed or restarted.
  Future<void> recoverInterruptedSyncOperations(int familyId) async {
    await ensureInitialized();
    await customUpdate(
      "UPDATE sync_outbox SET status = 'pending' WHERE family_id = ? AND status = 'syncing'",
      variables: [Variable.withInt(familyId)],
    );
  }

  Future<void> upsertWallet(Map<String, dynamic> wallet) async {
    await ensureInitialized();
    await customInsert(
      '''
      INSERT OR REPLACE INTO local_wallets (
        uuid, server_id, family_id, name, type, visibility, currency_code,
        account_number, institution_name, initial_balance, cached_balance,
        color, icon, is_excluded_from_total, is_archived, revision, sync_status, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      variables: [
        Variable.withString(wallet['uuid'].toString()),
        Variable((wallet['id'] ?? wallet['server_id']) as int?),
        Variable.withInt((wallet['family_id'] as int?) ?? 0),
        Variable.withString((wallet['name'] ?? '').toString()),
        Variable.withString((wallet['type'] ?? 'cash').toString()),
        Variable.withString((wallet['visibility'] ?? 'shared').toString()),
        Variable.withString((wallet['currency_code'] ?? 'IDR').toString()),
        Variable(wallet['account_number'] as String?),
        Variable(wallet['institution_name'] as String?),
        Variable.withString((wallet['initial_balance'] ?? '0.00').toString()),
        Variable.withString(
          (wallet['cached_balance'] ?? wallet['balance'] ?? '0.00').toString(),
        ),
        Variable(wallet['color'] as String?),
        Variable(wallet['icon'] as String?),
        Variable.withInt(
          (wallet['is_excluded_from_total'] == true ||
                  wallet['is_excluded_from_total'] == 1)
              ? 1
              : 0,
        ),
        Variable.withInt(
          (wallet['is_archived'] == true || wallet['is_archived'] == 1) ? 1 : 0,
        ),
        Variable.withInt((wallet['revision'] as int?) ?? 1),
        Variable.withString((wallet['sync_status'] ?? 'synced').toString()),
        Variable.withString(DateTime.now().toIso8601String()),
      ],
    );
  }

  /// Apply optimistic local wallet balance mutation when creating an offline transaction
  Future<void> applyLocalWalletBalanceDelta({
    required int familyId,
    required int walletId,
    required String type,
    required String amountDecimal,
    int? destinationWalletId,
  }) async {
    await ensureInitialized();
    final rows = await customSelect(
      'SELECT * FROM local_wallets WHERE family_id = ? AND (server_id = ? OR uuid = ? OR server_id = ? OR uuid = ?)',
      variables: [
        Variable.withInt(familyId),
        Variable.withInt(walletId),
        Variable.withString('offline-wallet-$walletId'),
        Variable.withInt(destinationWalletId ?? -1),
        Variable.withString('offline-wallet-${destinationWalletId ?? -1}'),
      ],
    ).get();

    for (final row in rows) {
      final data = Map<String, dynamic>.from(row.data);
      final srvId = data['server_id'] as int?;
      final currentBalance = (data['cached_balance'] ?? '0.00').toString();

      if (srvId == walletId || data['uuid'] == 'offline-wallet-$walletId') {
        final newBal = type == 'income'
            ? MoneyFormatter.add(currentBalance, amountDecimal)
            : MoneyFormatter.subtract(currentBalance, amountDecimal);
        await customUpdate(
          'UPDATE local_wallets SET cached_balance = ? WHERE uuid = ?',
          variables: [
            Variable.withString(newBal),
            Variable.withString(data['uuid'].toString()),
          ],
        );
      } else if (type == 'transfer' &&
          destinationWalletId != null &&
          (srvId == destinationWalletId ||
              data['uuid'] == 'offline-wallet-$destinationWalletId')) {
        final newBal = MoneyFormatter.add(currentBalance, amountDecimal);
        await customUpdate(
          'UPDATE local_wallets SET cached_balance = ? WHERE uuid = ?',
          variables: [
            Variable.withString(newBal),
            Variable.withString(data['uuid'].toString()),
          ],
        );
      }
    }
  }

  Future<void> reverseLocalWalletBalanceDelta({
    required int familyId,
    required int walletId,
    required String type,
    required String amountDecimal,
    int? destinationWalletId,
  }) async {
    await ensureInitialized();
    final wallets = await getWalletsByFamily(familyId);
    for (final wallet in wallets) {
      final id = wallet['server_id'] as int?;
      final uuid = wallet['uuid'].toString();
      final balance = wallet['cached_balance'].toString();
      String? next;
      if (id == walletId || uuid == 'offline-wallet-$walletId') {
        next = type == 'income'
            ? MoneyFormatter.subtract(balance, amountDecimal)
            : MoneyFormatter.add(balance, amountDecimal);
      }
      if (type == 'transfer' && destinationWalletId != null &&
          (id == destinationWalletId || uuid == 'offline-wallet-$destinationWalletId')) {
        next = MoneyFormatter.subtract(balance, amountDecimal);
      }
      if (next != null) {
        await customUpdate(
          'UPDATE local_wallets SET cached_balance = ? WHERE uuid = ?',
          variables: [Variable.withString(next), Variable.withString(uuid)],
        );
      }
    }
  }

  Future<List<Map<String, dynamic>>> getWalletsByFamily(int familyId) async {
    await ensureInitialized();
    final rows = await customSelect(
      'SELECT * FROM local_wallets WHERE family_id = ? AND is_archived = 0 ORDER BY name ASC',
      variables: [Variable.withInt(familyId)],
    ).get();

    return rows.map((row) => row.data).toList();
  }

  Future<void> updateLocalWallet(Map<String, dynamic> wallet) async {
    await ensureInitialized();
    await customUpdate(
      'UPDATE local_wallets SET name = ?, type = ?, visibility = ?, institution_name = ?, initial_balance = ?, cached_balance = ? WHERE uuid = ?',
      variables: [
        Variable.withString(wallet['name'].toString()),
        Variable.withString(wallet['type'].toString()),
        Variable.withString(wallet['visibility'].toString()),
        Variable(wallet['institution_name'] as String?),
        Variable.withString(wallet['initial_balance'].toString()),
        Variable.withString(wallet['cached_balance'].toString()),
        Variable.withString(wallet['uuid'].toString()),
      ],
    );
  }

  Future<void> deleteLocalWallet(String uuid) async {
    await ensureInitialized();
    await customUpdate('DELETE FROM local_wallets WHERE uuid = ?', variables: [Variable.withString(uuid)]);
  }

  Future<void> deleteLocalCategory(String uuid) async {
    await ensureInitialized();
    await customUpdate('DELETE FROM local_categories WHERE uuid = ?', variables: [Variable.withString(uuid)]);
  }

  Future<void> updateLocalCategoryName(String uuid, String name) async {
    await ensureInitialized();
    await customUpdate(
      'UPDATE local_categories SET name = ?, sync_status = ? WHERE uuid = ?',
      variables: [
        Variable.withString(name),
        Variable.withString('local'),
        Variable.withString(uuid),
      ],
    );
  }

  Future<void> upsertCategory(Map<String, dynamic> category) async {
    await ensureInitialized();
    await customInsert(
      '''
      INSERT OR REPLACE INTO local_categories (
        uuid, server_id, family_id, name, type, icon, color,
        is_system, sort_order, revision, sync_status, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      variables: [
        Variable.withString(category['uuid'].toString()),
        Variable((category['id'] ?? category['server_id']) as int?),
        Variable.withInt((category['family_id'] as int?) ?? 0),
        Variable.withString((category['name'] ?? '').toString()),
        Variable.withString((category['type'] ?? 'expense').toString()),
        Variable(category['icon'] as String?),
        Variable(category['color'] as String?),
        Variable.withInt(
          (category['is_system'] == true || category['is_system'] == 1) ? 1 : 0,
        ),
        Variable.withInt((category['sort_order'] as int?) ?? 0),
        Variable.withInt((category['revision'] as int?) ?? 1),
        Variable.withString((category['sync_status'] ?? 'synced').toString()),
        Variable.withString(DateTime.now().toIso8601String()),
      ],
    );
  }

  Future<List<Map<String, dynamic>>> getCategoriesByFamily(
    int familyId, {
    String? type,
  }) async {
    await ensureInitialized();
    if (type != null && type.isNotEmpty) {
      final rows = await customSelect(
        'SELECT * FROM local_categories WHERE family_id = ? AND type = ? ORDER BY sort_order ASC, name ASC',
        variables: [Variable.withInt(familyId), Variable.withString(type)],
      ).get();
      return rows.map((row) => row.data).toList();
    }

    final rows = await customSelect(
      'SELECT * FROM local_categories WHERE family_id = ? ORDER BY type ASC, sort_order ASC, name ASC',
      variables: [Variable.withInt(familyId)],
    ).get();
    return rows.map((row) => row.data).toList();
  }

  Future<void> upsertTransaction(Map<String, dynamic> tx) async {
    await ensureInitialized();
    final walletMap = tx['wallet'] is Map ? tx['wallet'] as Map : null;
    final destWalletMap =
        tx['destination_wallet'] is Map ? tx['destination_wallet'] as Map : null;
    final catMap = tx['category'] is Map ? tx['category'] as Map : null;

    await customInsert(
      '''
      INSERT OR REPLACE INTO local_transactions (
        uuid, server_id, family_id, wallet_id, wallet_name,
        destination_wallet_id, destination_wallet_name,
        category_id, category_name, category_icon, category_color,
        type, visibility, amount, transaction_date, description, notes,
        revision, sync_status, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      variables: [
        Variable.withString(tx['uuid'].toString()),
        Variable((tx['id'] ?? tx['server_id']) as int?),
        Variable.withInt((tx['family_id'] as int?) ?? 0),
        Variable.withInt((tx['wallet_id'] as int?) ?? 0),
        Variable((tx['wallet_name'] ?? walletMap?['name']) as String?),
        Variable(tx['destination_wallet_id'] as int?),
        Variable(
          (tx['destination_wallet_name'] ?? destWalletMap?['name']) as String?,
        ),
        Variable(tx['category_id'] as int?),
        Variable((tx['category_name'] ?? catMap?['name']) as String?),
        Variable((tx['category_icon'] ?? catMap?['icon']) as String?),
        Variable((tx['category_color'] ?? catMap?['color']) as String?),
        Variable.withString((tx['type'] ?? 'expense').toString()),
        Variable.withString((tx['visibility'] ?? 'shared').toString()),
        Variable.withString((tx['amount'] ?? '0.00').toString()),
        Variable.withString(
          (tx['transaction_date'] ?? DateTime.now().toIso8601String())
              .toString(),
        ),
        Variable(tx['description'] as String?),
        Variable(tx['notes'] as String?),
        Variable.withInt((tx['revision'] as int?) ?? 1),
        Variable.withString((tx['sync_status'] ?? 'synced').toString()),
        Variable.withString(DateTime.now().toIso8601String()),
      ],
    );
  }

  Future<Map<String, dynamic>?> getTransactionByUuid(String uuid) async {
    await ensureInitialized();
    final rows = await customSelect(
      'SELECT * FROM local_transactions WHERE uuid = ? LIMIT 1',
      variables: [Variable.withString(uuid)],
    ).get();
    if (rows.isEmpty) {
      return null;
    }
    return rows.first.data;
  }

  Future<List<Map<String, dynamic>>> getTransactionsByFamily(
    int familyId, {
    String? type,
  }) async {
    await ensureInitialized();
    if (type != null && type.isNotEmpty) {
      final rows = await customSelect(
        'SELECT * FROM local_transactions WHERE family_id = ? AND type = ? ORDER BY transaction_date DESC',
        variables: [Variable.withInt(familyId), Variable.withString(type)],
      ).get();
      return rows.map((row) => row.data).toList();
    }

    final rows = await customSelect(
      'SELECT * FROM local_transactions WHERE family_id = ? ORDER BY transaction_date DESC',
      variables: [Variable.withInt(familyId)],
    ).get();
    return rows.map((row) => row.data).toList();
  }

  Future<void> deleteLocalTransaction(String uuid) async {
    await ensureInitialized();
    final transaction = await getTransactionByUuid(uuid);
    if (transaction != null && transaction['sync_status'] == 'local') {
      await reverseLocalWalletBalanceDelta(
        familyId: (transaction['family_id'] as int?) ?? 1,
        walletId: (transaction['wallet_id'] as int?) ?? 0,
        type: transaction['type'].toString(),
        amountDecimal: transaction['amount'].toString(),
        destinationWalletId: transaction['destination_wallet_id'] as int?,
      );
    }
    await customUpdate(
      'DELETE FROM local_transactions WHERE uuid = ?',
      variables: [Variable.withString(uuid)],
    );
  }

  Future<void> upsertBudget(Map<String, dynamic> budget) async {
    await ensureInitialized();
    await customInsert(
      '''
      INSERT OR REPLACE INTO local_budgets (
        uuid, server_id, family_id, name, period_year, period_month,
        total_amount, notes, details_json, revision, sync_status, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      variables: [
        Variable.withString(budget['uuid'].toString()),
        Variable((budget['id'] ?? budget['server_id']) as int?),
        Variable.withInt((budget['family_id'] as int?) ?? 0),
        Variable.withString((budget['name'] ?? 'Anggaran').toString()),
        Variable.withInt((budget['period_year'] as int?) ?? 2026),
        Variable.withInt((budget['period_month'] as int?) ?? 1),
        Variable.withString((budget['total_amount'] ?? '0.00').toString()),
        Variable(budget['notes'] as String?),
        Variable.withString(jsonEncode(budget['details'] ?? const [])),
        Variable.withInt((budget['revision'] as int?) ?? 1),
        Variable.withString((budget['sync_status'] ?? 'synced').toString()),
        Variable.withString(DateTime.now().toIso8601String()),
      ],
    );
  }

  Future<void> enqueueSyncOperation({
    required String operationUuid,
    required int familyId,
    required String entityType,
    required String entityUuid,
    required String action,
    required Map<String, dynamic> payload,
    int baseRevision = 0,
  }) async {
    await ensureInitialized();
    await customInsert(
      '''
      INSERT OR REPLACE INTO sync_outbox (
        operation_uuid, family_id, entity_type, entity_uuid, action,
        base_revision, payload_json, status, retry_count, next_retry_at, created_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, 'pending', 0, NULL, ?)
      ''',
      variables: [
        Variable.withString(operationUuid),
        Variable.withInt(familyId),
        Variable.withString(entityType),
        Variable.withString(entityUuid),
        Variable.withString(action),
        Variable.withInt(baseRevision),
        Variable.withString(jsonEncode(payload)),
        Variable.withString(DateTime.now().toIso8601String()),
      ],
    );
  }

  /// Return outbox operations ready to be pushed (status == 'pending' or 'failed' whose next_retry_at is due).
  Future<List<Map<String, dynamic>>> getReadyOutboxOperations(
    int familyId, {
    DateTime? nowOverride,
  }) async {
    await ensureInitialized();
    final nowIso = (nowOverride ?? DateTime.now()).toIso8601String();
    final rows = await customSelect(
      '''
      SELECT * FROM sync_outbox
      WHERE family_id = ?
        AND (status = 'pending' OR (status = 'failed' AND (next_retry_at IS NULL OR next_retry_at <= ?)))
      ORDER BY created_at ASC
      ''',
      variables: [
        Variable.withInt(familyId),
        Variable.withString(nowIso),
      ],
    ).get();

    return rows.map((r) => r.data).toList();
  }

  Future<bool> hasPendingOutboxForEntity(String entityUuid) async {
    await ensureInitialized();
    final rows = await customSelect(
      "SELECT COUNT(*) as total FROM sync_outbox WHERE entity_uuid = ? AND status IN ('pending', 'syncing', 'failed')",
      variables: [Variable.withString(entityUuid)],
    ).get();
    if (rows.isEmpty) {
      return false;
    }
    return ((rows.first.data['total'] as int?) ?? 0) > 0;
  }

  Future<void> markOutboxOperationSynced(String operationUuid) async {
    await ensureInitialized();
    await customUpdate(
      'DELETE FROM sync_outbox WHERE operation_uuid = ?',
      variables: [Variable.withString(operationUuid)],
    );
  }

  /// Calculate exponential backoff delay: min(300, 2^retryCount * 5) seconds and schedule next_retry_at.
  static Duration computeExponentialBackoffDelay(
    int retryCount, {
    int jitterSeconds = 0,
  }) {
    final baseSeconds = min(300, pow(2, retryCount).toInt() * 5);
    return Duration(seconds: baseSeconds + jitterSeconds);
  }

  Future<DateTime> scheduleOutboxRetry({
    required String operationUuid,
    required String errorMessage,
    DateTime? nowOverride,
  }) async {
    await ensureInitialized();
    final rows = await customSelect(
      'SELECT retry_count FROM sync_outbox WHERE operation_uuid = ? LIMIT 1',
      variables: [Variable.withString(operationUuid)],
    ).get();

    final currentRetries = rows.isEmpty
        ? 0
        : ((rows.first.data['retry_count'] as int?) ?? 0);
    final nextRetryCount = currentRetries + 1;
    final delay = computeExponentialBackoffDelay(nextRetryCount);
    final nextRetryAt = (nowOverride ?? DateTime.now()).add(delay);

    await customUpdate(
      '''
      UPDATE sync_outbox
      SET status = 'failed',
          retry_count = ?,
          next_retry_at = ?,
          last_error = ?
      WHERE operation_uuid = ?
      ''',
      variables: [
        Variable.withInt(nextRetryCount),
        Variable.withString(nextRetryAt.toIso8601String()),
        Variable.withString(errorMessage),
        Variable.withString(operationUuid),
      ],
    );

    return nextRetryAt;
  }

  Future<void> markOutboxOperationRejected({
    required String operationUuid,
    required String errorMessage,
  }) async {
    await ensureInitialized();
    await customUpdate(
      "UPDATE sync_outbox SET status = 'rejected', last_error = ? WHERE operation_uuid = ?",
      variables: [
        Variable.withString(errorMessage),
        Variable.withString(operationUuid),
      ],
    );
  }

  Future<void> saveSyncConflict({
    required String conflictUuid,
    required String operationUuid,
    required int familyId,
    required String entityType,
    required String entityUuid,
    required int baseRevision,
    required int serverRevision,
    required Map<String, dynamic> localPayload,
    required Map<String, dynamic> serverPayload,
    String? conflictReason,
  }) async {
    await ensureInitialized();
    await customInsert(
      '''
      INSERT OR REPLACE INTO sync_conflicts (
        conflict_uuid, operation_uuid, family_id, entity_type, entity_uuid,
        base_revision, server_revision, local_payload_json, server_payload_json,
        conflict_reason, status, detected_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending', ?)
      ''',
      variables: [
        Variable.withString(conflictUuid),
        Variable.withString(operationUuid),
        Variable.withInt(familyId),
        Variable.withString(entityType),
        Variable.withString(entityUuid),
        Variable.withInt(baseRevision),
        Variable.withInt(serverRevision),
        Variable.withString(jsonEncode(localPayload)),
        Variable.withString(jsonEncode(serverPayload)),
        Variable(conflictReason),
        Variable.withString(DateTime.now().toIso8601String()),
      ],
    );

    await customUpdate(
      "UPDATE sync_outbox SET status = 'conflict' WHERE operation_uuid = ?",
      variables: [Variable.withString(operationUuid)],
    );

    if (entityType == 'transaction') {
      await customUpdate(
        "UPDATE local_transactions SET sync_status = 'conflict' WHERE uuid = ?",
        variables: [Variable.withString(entityUuid)],
      );
    }
  }

  Future<List<Map<String, dynamic>>> getPendingConflicts(int familyId) async {
    await ensureInitialized();
    final rows = await customSelect(
      "SELECT * FROM sync_conflicts WHERE family_id = ? AND status = 'pending' ORDER BY detected_at DESC",
      variables: [Variable.withInt(familyId)],
    ).get();
    return rows.map((r) => r.data).toList();
  }

  Future<void> markConflictResolved(
    String conflictUuid,
    String operationUuid,
  ) async {
    await ensureInitialized();
    await customUpdate(
      "UPDATE sync_conflicts SET status = 'resolved', resolved_at = ? WHERE conflict_uuid = ?",
      variables: [
        Variable.withString(DateTime.now().toIso8601String()),
        Variable.withString(conflictUuid),
      ],
    );
    await markOutboxOperationSynced(operationUuid);
  }

  Future<int> getLastServerCursor(int familyId) async {
    await ensureInitialized();
    final rows = await customSelect(
      'SELECT last_server_cursor FROM sync_metadata WHERE family_id = ? LIMIT 1',
      variables: [Variable.withInt(familyId)],
    ).get();
    if (rows.isEmpty) {
      return 0;
    }
    return (rows.first.data['last_server_cursor'] as int?) ?? 0;
  }

  Future<void> saveLastServerCursor({
    required int familyId,
    required String deviceUuid,
    required int cursor,
  }) async {
    await ensureInitialized();
    await customInsert(
      '''
      INSERT OR REPLACE INTO sync_metadata (
        family_id, device_uuid, last_server_cursor, last_synced_at
      ) VALUES (?, ?, ?, ?)
      ''',
      variables: [
        Variable.withInt(familyId),
        Variable.withString(deviceUuid),
        Variable.withInt(cursor),
        Variable.withString(DateTime.now().toIso8601String()),
      ],
    );
  }

  Future<int> getPendingOutboxCount(int familyId) async {
    await ensureInitialized();
    final rows = await customSelect(
      "SELECT COUNT(*) as total FROM sync_outbox WHERE family_id = ? AND status IN ('pending', 'failed')",
      variables: [Variable.withInt(familyId)],
    ).get();

    if (rows.isEmpty) {
      return 0;
    }
    return (rows.first.data['total'] as int?) ?? 0;
  }

  /// Menghapus seluruh cache lokal & antrean sinkronisasi untuk satu keluarga.
  Future<void> clearFamilyLocalData(int familyId) async {
    await ensureInitialized();
    const tables = [
      'local_transactions',
      'local_wallets',
      'local_categories',
      'local_budgets',
      'sync_outbox',
      'sync_conflicts',
      'sync_metadata',
    ];
    for (final table in tables) {
      await customUpdate(
        'DELETE FROM $table WHERE family_id = ?',
        variables: [Variable.withInt(familyId)],
      );
    }
  }

  Future<void> saveDeveloperFeedback({
    required String uuid,
    required String category,
    required String message,
    String? appVersion,
    String? platform,
  }) async {
    await ensureInitialized();
    await customInsert(
      '''
      INSERT INTO local_developer_feedback (
        uuid, category, message, app_version, platform, created_at
      ) VALUES (?, ?, ?, ?, ?, ?)
      ''',
      variables: [
        Variable.withString(uuid),
        Variable.withString(category),
        Variable.withString(message),
        Variable(appVersion),
        Variable(platform),
        Variable.withString(DateTime.now().toIso8601String()),
      ],
    );
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => db.close());
  return db;
});
