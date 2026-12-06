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

    await customStatement('''
      CREATE TABLE IF NOT EXISTS local_savings_goals (
        uuid TEXT PRIMARY KEY NOT NULL,
        family_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        target_amount TEXT NOT NULL DEFAULT '0.00',
        current_amount TEXT NOT NULL DEFAULT '0.00',
        updated_at TEXT NOT NULL
      )
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS local_debts (
        uuid TEXT PRIMARY KEY NOT NULL,
        family_id INTEGER NOT NULL,
        type TEXT NOT NULL,
        counterparty_name TEXT NOT NULL,
        principal_amount TEXT NOT NULL DEFAULT '0.00',
        remaining_amount TEXT NOT NULL DEFAULT '0.00',
        status TEXT NOT NULL DEFAULT 'active',
        updated_at TEXT NOT NULL
      )
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS local_bills (
        uuid TEXT PRIMARY KEY NOT NULL,
        family_id INTEGER NOT NULL,
        category_id INTEGER,
        name TEXT NOT NULL,
        amount TEXT NOT NULL DEFAULT '0.00',
        frequency TEXT NOT NULL DEFAULT 'monthly',
        next_due_date TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await customStatement('''
      CREATE TABLE IF NOT EXISTS local_recurring_transactions (
        uuid TEXT PRIMARY KEY NOT NULL,
        family_id INTEGER NOT NULL,
        wallet_id INTEGER NOT NULL,
        category_id INTEGER,
        type TEXT NOT NULL,
        amount TEXT NOT NULL DEFAULT '0.00',
        frequency TEXT NOT NULL DEFAULT 'monthly',
        next_run_date TEXT NOT NULL,
        description TEXT,
        updated_at TEXT NOT NULL
      )
    ''');

    _initialized = true;
  }

  Future<void> seedOfflineDefaults() async {
    await ensureInitialized();
    final existing = await getCategoriesByFamily(1);
    const defaults = <(String, String)>[
      ('Gaji', 'income'), ('Bonus', 'income'), ('Lainnya', 'income'),
      ('Makanan', 'expense'), ('Transportasi', 'expense'),
      ('Belanja', 'expense'), ('Tagihan', 'expense'), ('Kesehatan', 'expense'),
      ('Pendidikan', 'expense'), ('Lainnya', 'expense'),
    ];
    if (existing.any((category) => category['uuid'] == 'offline-category-0')) {
      for (var i = 0; i < defaults.length; i++) {
        final match = existing
            .where((c) => c['uuid'] == 'offline-category-$i')
            .firstOrNull;
        if (match != null && match['server_id'] == null) {
          await customUpdate(
            'UPDATE local_categories SET server_id = ? WHERE uuid = ?',
            variables: [
              Variable.withInt(i + 1),
              Variable.withString('offline-category-$i'),
            ],
          );
        }
      }
      return;
    }
    for (var i = 0; i < defaults.length; i++) {
      await upsertCategory({
        'id': i + 1,
        'server_id': i + 1,
        'uuid': 'offline-category-$i',
        'family_id': 1,
        'name': defaults[i].$1,
        'type': defaults[i].$2,
        'is_system': true,
        'sort_order': i,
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

  String _formatMinorUnitsToDecimal(int minorUnits) {
    final isNeg = minorUnits < 0;
    final absVal = minorUnits.abs();
    final whole = absVal ~/ 100;
    final frac = (absVal % 100).toString().padLeft(2, '0');
    return '${isNeg ? '-' : ''}$whole.$frac';
  }

  Future<List<Map<String, dynamic>>> getBudgetsByFamily(
    int familyId, {
    int? periodYear,
    int? periodMonth,
  }) async {
    await ensureInitialized();
    final whereClauses = <String>['family_id = ?'];
    final vars = <Variable>[Variable.withInt(familyId)];
    if (periodYear != null) {
      whereClauses.add('period_year = ?');
      vars.add(Variable.withInt(periodYear));
    }
    if (periodMonth != null) {
      whereClauses.add('period_month = ?');
      vars.add(Variable.withInt(periodMonth));
    }
    final rows = await customSelect(
      'SELECT * FROM local_budgets WHERE ${whereClauses.join(' AND ')} ORDER BY period_year DESC, period_month DESC, updated_at DESC',
      variables: vars,
    ).get();

    return rows.map((row) {
      final data = Map<String, dynamic>.from(row.data);
      final detailsRaw = data['details_json'];
      if (detailsRaw is String && detailsRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(detailsRaw);
          data['details'] = decoded is List ? decoded : const [];
        } catch (_) {
          data['details'] = const [];
        }
      } else {
        data['details'] = const [];
      }
      return data;
    }).toList();
  }

  Future<Map<String, dynamic>?> getBudgetByUuid(String uuid) async {
    await ensureInitialized();
    final rows = await customSelect(
      'SELECT * FROM local_budgets WHERE uuid = ? LIMIT 1',
      variables: [Variable.withString(uuid)],
    ).get();
    if (rows.isEmpty) return null;
    final data = Map<String, dynamic>.from(rows.first.data);
    final detailsRaw = data['details_json'];
    if (detailsRaw is String && detailsRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(detailsRaw);
        data['details'] = decoded is List ? decoded : const [];
      } catch (_) {
        data['details'] = const [];
      }
    } else {
      data['details'] = const [];
    }
    return data;
  }

  Future<void> deleteLocalBudget(String uuid) async {
    await ensureInitialized();
    await customUpdate(
      'DELETE FROM local_budgets WHERE uuid = ?',
      variables: [Variable.withString(uuid)],
    );
  }

  Future<Map<String, dynamic>> getBudgetProgressOffline(
    int familyId,
    Map<String, dynamic> budget,
  ) async {
    await ensureInitialized();
    final year = (budget['period_year'] as num?)?.toInt() ?? DateTime.now().year;
    final month =
        (budget['period_month'] as num?)?.toInt() ?? DateTime.now().month;
    final monthPrefix = '$year-${month.toString().padLeft(2, '0')}';

    final txs = await getTransactionsByFamily(familyId, type: 'expense');
    final categories = await getCategoriesByFamily(familyId);
    final categoryNames = <int, String>{};
    for (final cat in categories) {
      final cid = (cat['server_id'] ?? cat['id']) as int?;
      if (cid != null) {
        categoryNames[cid] = (cat['name'] ?? 'Kategori').toString();
      }
    }

    final spentByCat = <int, int>{};
    int totalActualSpentMinor = 0;
    for (final tx in txs) {
      final dateStr = (tx['transaction_date'] ?? '').toString();
      if (!dateStr.startsWith(monthPrefix)) continue;
      final amtMinor =
          MoneyFormatter.parseToMinorUnits((tx['amount'] ?? '0.00').toString());
      totalActualSpentMinor += amtMinor;
      final cid = (tx['category_id'] as num?)?.toInt();
      if (cid != null) {
        spentByCat[cid] = (spentByCat[cid] ?? 0) + amtMinor;
      }
    }

    final details = (budget['details'] is List)
        ? (budget['details'] as List).whereType<Map<String, dynamic>>().toList()
        : const <Map<String, dynamic>>[];

    int allocatedCategoriesMinor = 0;
    int budgetedCategoriesSpentMinor = 0;
    final budgetedCatIds = <int>{};
    final categoryProgress = <Map<String, dynamic>>[];

    for (final d in details) {
      final cid = (d['category_id'] as num?)?.toInt();
      if (cid == null) continue;
      budgetedCatIds.add(cid);
      final limitMinor =
          MoneyFormatter.parseToMinorUnits((d['amount'] ?? '0.00').toString());
      final spentMinor = spentByCat[cid] ?? 0;
      allocatedCategoriesMinor += limitMinor;
      budgetedCategoriesSpentMinor += spentMinor;
      categoryProgress.add({
        'category_id': cid,
        'category_name': categoryNames[cid] ?? 'Kategori',
        'budgeted_amount': _formatMinorUnitsToDecimal(limitMinor),
        'actual_spent': _formatMinorUnitsToDecimal(spentMinor),
      });
    }

    int unbudgetedSpentMinor = 0;
    for (final entry in spentByCat.entries) {
      if (!budgetedCatIds.contains(entry.key)) {
        unbudgetedSpentMinor += entry.value;
      }
    }

    return {
      'allocated_categories_amount':
          _formatMinorUnitsToDecimal(allocatedCategoriesMinor),
      'total_budgeted_amount': (budget['total_amount'] ?? '0.00').toString(),
      'budgeted_categories_spent':
          _formatMinorUnitsToDecimal(budgetedCategoriesSpentMinor),
      'total_actual_spent': _formatMinorUnitsToDecimal(totalActualSpentMinor),
      'unbudgeted_categories_spent':
          _formatMinorUnitsToDecimal(unbudgetedSpentMinor),
      'categories': categoryProgress,
    };
  }

  Future<List<Map<String, dynamic>>> getSavingsGoalsByFamily(
    int familyId,
  ) async {
    await ensureInitialized();
    final rows = await customSelect(
      'SELECT * FROM local_savings_goals WHERE family_id = ? ORDER BY updated_at DESC',
      variables: [Variable.withInt(familyId)],
    ).get();
    return rows.map((row) {
      final data = Map<String, dynamic>.from(row.data);
      final targetMinor = MoneyFormatter.parseToMinorUnits(
        (data['target_amount'] ?? '0.00').toString(),
      );
      final currentMinor = MoneyFormatter.parseToMinorUnits(
        (data['current_amount'] ?? '0.00').toString(),
      );
      final pct = targetMinor > 0
          ? ((currentMinor * 100.0) / targetMinor).clamp(0.0, 100.0)
          : 0.0;
      data['progress_percent'] = pct.toStringAsFixed(1);
      return data;
    }).toList();
  }

  Future<void> upsertSavingsGoal(Map<String, dynamic> goal) async {
    await ensureInitialized();
    await customInsert(
      '''
      INSERT OR REPLACE INTO local_savings_goals (
        uuid, family_id, name, target_amount, current_amount, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?)
      ''',
      variables: [
        Variable.withString(goal['uuid'].toString()),
        Variable.withInt((goal['family_id'] as int?) ?? 1),
        Variable.withString((goal['name'] ?? 'Target Tabungan').toString()),
        Variable.withString((goal['target_amount'] ?? '0.00').toString()),
        Variable.withString((goal['current_amount'] ?? '0.00').toString()),
        Variable.withString(DateTime.now().toIso8601String()),
      ],
    );
  }

  Future<void> addSavingsDepositOffline(
    String uuid,
    String amountDecimal,
  ) async {
    await ensureInitialized();
    final rows = await customSelect(
      'SELECT * FROM local_savings_goals WHERE uuid = ? LIMIT 1',
      variables: [Variable.withString(uuid)],
    ).get();
    if (rows.isEmpty) return;
    final current = MoneyFormatter.parseToMinorUnits(
      (rows.first.data['current_amount'] ?? '0.00').toString(),
    );
    final delta = MoneyFormatter.parseToMinorUnits(amountDecimal);
    await customUpdate(
      'UPDATE local_savings_goals SET current_amount = ?, updated_at = ? WHERE uuid = ?',
      variables: [
        Variable.withString(_formatMinorUnitsToDecimal(current + delta)),
        Variable.withString(DateTime.now().toIso8601String()),
        Variable.withString(uuid),
      ],
    );
  }

  Future<void> deleteLocalSavingsGoal(String uuid) async {
    await ensureInitialized();
    await customUpdate(
      'DELETE FROM local_savings_goals WHERE uuid = ?',
      variables: [Variable.withString(uuid)],
    );
  }

  Future<List<Map<String, dynamic>>> getDebtsByFamily(int familyId) async {
    await ensureInitialized();
    final rows = await customSelect(
      'SELECT * FROM local_debts WHERE family_id = ? ORDER BY updated_at DESC',
      variables: [Variable.withInt(familyId)],
    ).get();
    return rows.map((row) => Map<String, dynamic>.from(row.data)).toList();
  }

  Future<void> upsertDebt(Map<String, dynamic> debt) async {
    await ensureInitialized();
    await customInsert(
      '''
      INSERT OR REPLACE INTO local_debts (
        uuid, family_id, type, counterparty_name, principal_amount,
        remaining_amount, status, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      variables: [
        Variable.withString(debt['uuid'].toString()),
        Variable.withInt((debt['family_id'] as int?) ?? 1),
        Variable.withString((debt['type'] ?? 'payable').toString()),
        Variable.withString((debt['counterparty_name'] ?? '').toString()),
        Variable.withString((debt['principal_amount'] ?? '0.00').toString()),
        Variable.withString((debt['remaining_amount'] ?? '0.00').toString()),
        Variable.withString((debt['status'] ?? 'active').toString()),
        Variable.withString(DateTime.now().toIso8601String()),
      ],
    );
  }

  Future<void> addDebtPaymentOffline(String uuid, String amountDecimal) async {
    await ensureInitialized();
    final rows = await customSelect(
      'SELECT * FROM local_debts WHERE uuid = ? LIMIT 1',
      variables: [Variable.withString(uuid)],
    ).get();
    if (rows.isEmpty) return;
    final remaining = MoneyFormatter.parseToMinorUnits(
      (rows.first.data['remaining_amount'] ?? '0.00').toString(),
    );
    final payment = MoneyFormatter.parseToMinorUnits(amountDecimal);
    final nextRemaining = (remaining - payment).clamp(0, remaining);
    final nextStatus = nextRemaining == 0 ? 'settled' : 'active';
    await customUpdate(
      'UPDATE local_debts SET remaining_amount = ?, status = ?, updated_at = ? WHERE uuid = ?',
      variables: [
        Variable.withString(_formatMinorUnitsToDecimal(nextRemaining)),
        Variable.withString(nextStatus),
        Variable.withString(DateTime.now().toIso8601String()),
        Variable.withString(uuid),
      ],
    );
  }

  Future<void> deleteLocalDebt(String uuid) async {
    await ensureInitialized();
    await customUpdate(
      'DELETE FROM local_debts WHERE uuid = ?',
      variables: [Variable.withString(uuid)],
    );
  }

  Future<List<Map<String, dynamic>>> getBillsByFamily(int familyId) async {
    await ensureInitialized();
    final rows = await customSelect(
      'SELECT * FROM local_bills WHERE family_id = ? ORDER BY next_due_date ASC',
      variables: [Variable.withInt(familyId)],
    ).get();
    return rows.map((row) => Map<String, dynamic>.from(row.data)).toList();
  }

  Future<void> upsertBill(Map<String, dynamic> bill) async {
    await ensureInitialized();
    await customInsert(
      '''
      INSERT OR REPLACE INTO local_bills (
        uuid, family_id, category_id, name, amount, frequency, next_due_date, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      variables: [
        Variable.withString(bill['uuid'].toString()),
        Variable.withInt((bill['family_id'] as int?) ?? 1),
        Variable((bill['category_id'] as num?)?.toInt()),
        Variable.withString((bill['name'] ?? 'Tagihan').toString()),
        Variable.withString((bill['amount'] ?? '0.00').toString()),
        Variable.withString((bill['frequency'] ?? 'monthly').toString()),
        Variable.withString((bill['next_due_date'] ?? '').toString()),
        Variable.withString(DateTime.now().toIso8601String()),
      ],
    );
  }

  Future<void> deleteLocalBill(String uuid) async {
    await ensureInitialized();
    await customUpdate(
      'DELETE FROM local_bills WHERE uuid = ?',
      variables: [Variable.withString(uuid)],
    );
  }

  Future<List<Map<String, dynamic>>> getRecurringTransactionsByFamily(
    int familyId,
  ) async {
    await ensureInitialized();
    final rows = await customSelect(
      'SELECT * FROM local_recurring_transactions WHERE family_id = ? ORDER BY next_run_date ASC',
      variables: [Variable.withInt(familyId)],
    ).get();
    return rows.map((row) => Map<String, dynamic>.from(row.data)).toList();
  }

  Future<void> upsertRecurringTransaction(Map<String, dynamic> rec) async {
    await ensureInitialized();
    await customInsert(
      '''
      INSERT OR REPLACE INTO local_recurring_transactions (
        uuid, family_id, wallet_id, category_id, type, amount,
        frequency, next_run_date, description, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''',
      variables: [
        Variable.withString(rec['uuid'].toString()),
        Variable.withInt((rec['family_id'] as int?) ?? 1),
        Variable.withInt((rec['wallet_id'] as num?)?.toInt() ?? 0),
        Variable((rec['category_id'] as num?)?.toInt()),
        Variable.withString((rec['type'] ?? 'expense').toString()),
        Variable.withString((rec['amount'] ?? '0.00').toString()),
        Variable.withString((rec['frequency'] ?? 'monthly').toString()),
        Variable.withString((rec['next_run_date'] ?? '').toString()),
        Variable(rec['description'] as String?),
        Variable.withString(DateTime.now().toIso8601String()),
      ],
    );
  }

  Future<void> deleteLocalRecurringTransaction(String uuid) async {
    await ensureInitialized();
    await customUpdate(
      'DELETE FROM local_recurring_transactions WHERE uuid = ?',
      variables: [Variable.withString(uuid)],
    );
  }

  Future<void> runRecurringTransactionOffline(
    int familyId,
    Map<String, dynamic> rec,
  ) async {
    await ensureInitialized();
    final localId = await nextOfflineId();
    final walletId = (rec['wallet_id'] as num?)?.toInt() ?? 0;
    final categoryId = (rec['category_id'] as num?)?.toInt();
    final type = (rec['type'] ?? 'expense').toString();
    final amount = (rec['amount'] ?? '0.00').toString();
    final today = DateTime.now().toIso8601String().substring(0, 10);

    final wallets = await getWalletsByFamily(familyId);
    final wallet = wallets
        .where((w) =>
            (w['server_id'] as int?) == walletId ||
            w['uuid'] == 'offline-wallet-$walletId')
        .firstOrNull;
    final categories = await getCategoriesByFamily(familyId);
    final category = categoryId == null
        ? null
        : categories
            .where((c) =>
                (c['server_id'] as int?) == categoryId ||
                c['uuid'] == 'offline-category-$categoryId')
            .firstOrNull;

    await upsertTransaction({
      'uuid': 'offline-tx-$localId',
      'id': localId,
      'server_id': localId,
      'family_id': familyId,
      'wallet_id': walletId,
      'wallet_name': wallet?['name'],
      'category_id': categoryId,
      'category_name': category?['name'],
      'type': type,
      'visibility': 'private',
      'amount': amount,
      'transaction_date': today,
      'description': (rec['description'] ?? 'Transaksi Rutin').toString(),
      'sync_status': 'local',
    });

    await applyLocalWalletBalanceDelta(
      familyId: familyId,
      walletId: walletId,
      type: type,
      amountDecimal: amount,
    );

    final currentNext =
        DateTime.tryParse((rec['next_run_date'] ?? today).toString()) ??
            DateTime.now();
    final freq = (rec['frequency'] ?? 'monthly').toString();
    final nextRun = switch (freq) {
      'daily' => currentNext.add(const Duration(days: 1)),
      'weekly' => currentNext.add(const Duration(days: 7)),
      'yearly' =>
        DateTime(currentNext.year + 1, currentNext.month, currentNext.day),
      _ => DateTime(currentNext.year, currentNext.month + 1, currentNext.day),
    };

    await customUpdate(
      'UPDATE local_recurring_transactions SET next_run_date = ?, updated_at = ? WHERE uuid = ?',
      variables: [
        Variable.withString(nextRun.toIso8601String().substring(0, 10)),
        Variable.withString(DateTime.now().toIso8601String()),
        Variable.withString(rec['uuid'].toString()),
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
      'local_savings_goals',
      'local_debts',
      'local_bills',
      'local_recurring_transactions',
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
