import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:family_finance/app.dart';
import 'package:family_finance/core/database/app_database.dart';
import 'package:family_finance/core/errors/app_exception.dart';
import 'package:family_finance/core/network/api_client.dart';
import 'package:family_finance/core/security/secure_storage_service.dart';
import 'package:family_finance/core/sync/sync_engine.dart';
import 'package:family_finance/core/theme/app_colors.dart';
import 'package:family_finance/core/theme/app_theme.dart';
import 'package:family_finance/core/utils/money_formatter.dart';
import 'package:family_finance/core/utils/thousands_separator_formatter.dart';
import 'package:family_finance/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:family_finance/features/auth/domain/entities/user_entity.dart';
import 'package:family_finance/features/auth/domain/repositories/auth_repository.dart';
import 'package:family_finance/features/transactions/data/repositories/transaction_repository_impl.dart';
import 'package:family_finance/shared/widgets/balance_card.dart';
import 'package:family_finance/shared/widgets/budget_progress_card.dart';
import 'package:family_finance/shared/widgets/custom_bottom_navigation.dart';
import 'package:family_finance/shared/widgets/income_expense_card.dart';
import 'package:family_finance/shared/widgets/transaction_tile.dart';
import 'package:family_finance/shared/widgets/wallet_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestAuthRepository implements AuthRepository {
  @override
  Future<UserEntity?> restoreSession() async => null;

  @override
  Future<UserEntity> login({
    required String email,
    required String password,
  }) async {
    return const UserEntity(
      id: 1,
      uuid: '01934f80-0000-7000-8000-000000000001',
      name: 'Aryo Pratama',
      email: 'aryo@example.com',
      defaultFamilyId: 10,
      families: [
        FamilySummaryEntity(
          id: 10,
          uuid: '01934f80-1111-7000-8000-000000000010',
          name: 'Keluarga Aryo',
          currencyCode: 'IDR',
          roleSlug: 'owner',
        ),
      ],
    );
  }

  @override
  Future<UserEntity> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    String? phone,
    String? familyName,
  }) async {
    return UserEntity(
      id: 2,
      uuid: '01934f80-0000-7000-8000-000000000002',
      name: name,
      email: email,
      families: const [],
    );
  }

  @override
  Future<void> logout() async {}

  @override
  Future<FamilySummaryEntity> createFamily({
    required String name,
    String currencyCode = 'IDR',
  }) async {
    return FamilySummaryEntity(
      id: 11,
      uuid: '01934f80-1111-7000-8000-000000000011',
      name: name,
      currencyCode: currencyCode,
    );
  }

  @override
  Future<FamilySummaryEntity> acceptInvitation({
    required String invitationCode,
  }) async {
    return const FamilySummaryEntity(
      id: 12,
      uuid: '01934f80-1111-7000-8000-000000000012',
      name: 'Keluarga Undangan',
    );
  }

  @override
  Future<void> switchFamily(int familyId) async {}

  @override
  Future<List<Map<String, dynamic>>> fetchFamilyMembers(int familyId) async =>
      const [];

  @override
  Future<String> createInvitation({
    required int familyId,
    required String role,
    String? email,
  }) async =>
      'FF-TEST-1234';

  @override
  Future<void> resetFamilyData({
    required int familyId,
    required String mode,
    required String password,
    required String confirmation,
  }) async {}

  @override
  Future<void> resetPersonalData({
    required int familyId,
    required String password,
    required String confirmation,
  }) async {}
}

class _ControllableSyncApiClient extends ApiClient {
  bool isOffline = false;
  Map<String, dynamic> Function(String path, Map<String, dynamic>? data)?
      onPostHandler;
  Map<String, dynamic> Function(String path, Map<String, dynamic>? query)?
      onGetHandler;

  _ControllableSyncApiClient()
      : super(
          dio: Dio(),
          secureStorage: InMemorySecureStorageDataSource(),
        );

  @override
  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? data,
    Map<String, dynamic>? headers,
  }) async {
    if (isOffline) {
      throw const AppException(
        message: 'Tidak ada koneksi internet.',
        errorCode: 'NETWORK_ERROR',
      );
    }
    if (onPostHandler != null) {
      return onPostHandler!(path, data);
    }
    return {'success': true, 'data': <String, dynamic>{}};
  }

  @override
  Future<Map<String, dynamic>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Map<String, dynamic>? headers,
  }) async {
    if (isOffline) {
      throw const AppException(
        message: 'Tidak ada koneksi internet.',
        errorCode: 'NETWORK_ERROR',
      );
    }
    if (onGetHandler != null) {
      return onGetHandler!(path, queryParameters);
    }
    return {'success': true, 'data': <String, dynamic>{}};
  }
}

void main() {
  group('PHASE 8 — MoneyFormatter & Design System Tests', () {
    test('MoneyFormatter performs exact integer minor-unit arithmetic and IDR formatting', () {
      expect(MoneyFormatter.parseToMinorUnits('1500000.00'), 150000000);
      expect(MoneyFormatter.parseToMinorUnits('250000.75'), 25000075);

      final sum = MoneyFormatter.add('1500000.25', '249999.75');
      expect(sum, '1750000.00');

      final diff = MoneyFormatter.subtract(sum, '500000.00');
      expect(diff, '1250000.00');

      expect(MoneyFormatter.formatIdr('1500000.00'), 'Rp 1.500.000');
      expect(MoneyFormatter.formatIdr('75000.50'), 'Rp 75.000,50');
      expect(
        MoneyFormatter.formatIdr('6000000.00', showSign: true),
        '+Rp 6.000.000',
      );
      expect(
        ThousandsSeparatorInputFormatter.formatDigits('1500000'),
        '1.500.000',
      );
      expect(
        ThousandsSeparatorInputFormatter.formatDigits('00075000'),
        '75.000',
      );
    });

    test('AppTheme provides light and dark themes with official #16A34A primary color', () {
      expect(AppTheme.lightTheme.colorScheme.primary, AppColors.primary);
      expect(AppTheme.darkTheme.colorScheme.primary, AppColors.primaryBright);
      expect(AppTheme.lightTheme.colorScheme.secondary, AppColors.secondary);
    });

    testWidgets('Reusable fintech widgets render Indonesian currency and labels accurately', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  BalanceCard(
                    familyName: 'Keluarga Santoso',
                    totalBalanceDecimal: '17000000.00',
                  ),
                  IncomeExpenseCard(
                    incomeDecimal: '8000000.00',
                    expenseDecimal: '2000000.00',
                  ),
                  BudgetProgressCard(
                    budgetedDecimal: '5000000.00',
                    spentDecimal: '2000000.00',
                    remainingDecimal: '3000000.00',
                    utilizationPercent: 40.0,
                  ),
                  WalletCard(
                    name: 'BCA Keluarga',
                    typeLabel: 'Rekening Bank',
                    balanceDecimal: '10000000.00',
                  ),
                  TransactionTile(
                    title: 'Belanja Bulanan Pasar',
                    subtitle: 'Makanan & Kebutuhan Dapur • BCA Keluarga',
                    amountDecimal: '250000.00',
                    type: 'expense',
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Keluarga Santoso'), findsOneWidget);
      expect(find.text('Rp 17.000.000'), findsOneWidget);
      expect(find.text('Rp 8.000.000'), findsOneWidget);
      expect(find.text('Rp 3.000.000'), findsOneWidget);
      expect(find.text('BCA Keluarga'), findsOneWidget);
      expect(find.text('Belanja Bulanan Pasar'), findsOneWidget);
      expect(find.text('-Rp 250.000'), findsOneWidget);
    });
  });

  group('PHASE 11 — Offline-First Synchronization Engine Tests', () {
    test('Offline transaction creation saves to SQLite immediately, projects local wallet balance, and enqueues outbox', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => db.close());

      final fakeApi = _ControllableSyncApiClient()..isOffline = true;
      final txRepo = TransactionRepository(apiClient: fakeApi, localDb: db);

      // Seed local wallet with 5,000,000.00 balance
      await db.upsertWallet({
        'uuid': '01934f88-1111-7000-8000-000000000001',
        'id': 1,
        'family_id': 10,
        'name': 'BCA Utama',
        'type': 'bank',
        'initial_balance': '5000000.00',
        'cached_balance': '5000000.00',
      });

      // Create an expense of 300,000.00 while offline
      final createdTx = await txRepo.createTransaction(
        familyId: 10,
        type: 'expense',
        walletId: 1,
        walletName: 'BCA Utama',
        categoryId: 5,
        categoryName: 'Makanan & Kebutuhan Dapur',
        amountDecimal: '300000.00',
        transactionDate: '2026-11-22T09:00:00',
        description: 'Makan Siang Offline',
      );

      expect(createdTx.uuid.isNotEmpty, true);
      expect(createdTx.syncStatus, 'pending');

      // 1. Transaction is immediately available in local transaction list while offline
      final localTxs = await txRepo.getTransactions(familyId: 10);
      expect(localTxs.length, 1);
      expect(localTxs.first.description, 'Makan Siang Offline');

      // 2. Local wallet balance is optimistically projected to 4,700,000.00
      final localWallets = await db.getWalletsByFamily(10);
      expect(localWallets.first['cached_balance'], '4700000.00');

      // 3. Outbox has 1 pending operation
      expect(await db.getPendingOutboxCount(10), 1);
    });

    test('SyncEngine handles network disconnection with exponential backoff retry, conflict detection & resolution, tombstones, and bootstrap resync', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => db.close());

      final storage = InMemorySecureStorageDataSource();
      final fakeApi = _ControllableSyncApiClient();
      final syncEngine = SyncEngine(
        apiClient: fakeApi,
        localDb: db,
        secureStorage: storage,
      );

      final baseTime = DateTime(2026, 11, 22, 10, 0, 0);

      // Enqueue 2 operations: op-1 (will conflict) and op-2 (will apply)
      await db.upsertTransaction({
        'uuid': 'tx-uuid-1',
        'family_id': 10,
        'wallet_id': 1,
        'type': 'expense',
        'amount': '250000.00',
        'transaction_date': '2026-11-22T10:00:00',
        'description': 'Lokal v1',
        'sync_status': 'pending',
      });

      await db.enqueueSyncOperation(
        operationUuid: 'op-uuid-1',
        familyId: 10,
        entityType: 'transaction',
        entityUuid: 'tx-uuid-1',
        action: 'upsert',
        baseRevision: 1,
        payload: {'amount': '250000.00', 'description': 'Lokal v1'},
      );

      await db.enqueueSyncOperation(
        operationUuid: 'op-uuid-2',
        familyId: 10,
        entityType: 'transaction',
        entityUuid: 'tx-uuid-2',
        action: 'upsert',
        baseRevision: 0,
        payload: {'amount': '100000.00', 'description': 'Baru Offline'},
      );

      // 1. Simulate connection drop during push -> schedules exponential backoff retry (2^1 * 5 = 10s)
      fakeApi.isOffline = true;
      final offlineReport = await syncEngine.synchronize(
        10,
        nowOverride: baseTime,
      );
      expect(offlineReport.failedCount, 2);

      // Immediate retry 3 seconds later should NOT pick up the operations yet (backoff is 10s)
      final notDueYet = await db.getReadyOutboxOperations(
        10,
        nowOverride: baseTime.add(const Duration(seconds: 3)),
      );
      expect(notDueYet.isEmpty, true);

      // After 11 seconds, backoff has elapsed and operations are ready for retry
      final dueNow = await db.getReadyOutboxOperations(
        10,
        nowOverride: baseTime.add(const Duration(seconds: 11)),
      );
      expect(dueNow.length, 2);

      // 2. Reconnect network: server returns 'conflict' for op-uuid-1 and 'applied' for op-uuid-2,
      // plus 1 tombstone ('delete') during /sync/pull
      fakeApi.isOffline = false;
      fakeApi.onPostHandler = (path, data) {
        if (path == '/sync/push') {
          final ops = (data?['operations'] as List?) ?? const [];
          if (ops.length == 1 && ops.first['force_overwrite'] == true) {
            return {
              'success': true,
              'data': {
                'results': [
                  {
                    'operation_uuid': ops.first['operation_uuid'],
                    'entity_uuid': 'tx-uuid-1',
                    'status': 'applied',
                    'server_revision': 3,
                    'server_record': {
                      'id': 501,
                      'uuid': 'tx-uuid-1',
                      'family_id': 10,
                      'wallet_id': 1,
                      'type': 'expense',
                      'amount': '250000.00',
                      'description': 'Lokal v1 (Disetujui)',
                      'revision': 3,
                    },
                  },
                ],
                'latest_server_cursor': 25,
              },
            };
          }

          return {
            'success': true,
            'data': {
              'results': [
                {
                  'operation_uuid': 'op-uuid-1',
                  'entity_uuid': 'tx-uuid-1',
                  'status': 'conflict',
                  'base_revision': 1,
                  'server_revision': 2,
                  'conflict_reason': 'Diubah di perangkat lain.',
                  'server_record': {
                    'id': 501,
                    'uuid': 'tx-uuid-1',
                    'family_id': 10,
                    'wallet_id': 1,
                    'type': 'expense',
                    'amount': '150000.00',
                    'description': 'Versi Server v2',
                    'revision': 2,
                  },
                },
                {
                  'operation_uuid': 'op-uuid-2',
                  'entity_uuid': 'tx-uuid-2',
                  'status': 'applied',
                  'server_revision': 1,
                  'server_record': {
                    'id': 502,
                    'uuid': 'tx-uuid-2',
                    'family_id': 10,
                    'wallet_id': 1,
                    'type': 'expense',
                    'amount': '100000.00',
                    'description': 'Baru Offline',
                    'revision': 1,
                  },
                },
              ],
              'latest_server_cursor': 20,
            },
          };
        }
        return {'success': true, 'data': <String, dynamic>{}};
      };

      // Seed a transaction that will be deleted via tombstone pull
      await db.upsertTransaction({
        'uuid': 'tx-to-be-deleted-by-tombstone',
        'family_id': 10,
        'wallet_id': 1,
        'type': 'expense',
        'amount': '50000.00',
        'transaction_date': '2026-11-22T07:00:00',
      });

      fakeApi.onGetHandler = (path, query) {
        if (path == '/sync/pull') {
          return {
            'success': true,
            'data': {
              'after_cursor': 0,
              'next_cursor': 20,
              'has_more': false,
              'operations': [
                {
                  'cursor': 20,
                  'operation_uuid': 'srv-del-1',
                  'entity_type': 'transaction',
                  'entity_uuid': 'tx-to-be-deleted-by-tombstone',
                  'action': 'delete',
                  'entity_revision': 2,
                  'payload': <String, dynamic>{},
                },
              ],
            },
          };
        }
        if (path == '/sync/bootstrap') {
          return {
            'success': true,
            'data': {
              'bootstrap_cursor': 50,
              'wallets': [
                {
                  'id': 1,
                  'uuid': 'boot-wallet-1',
                  'family_id': 10,
                  'name': 'Dompet Bootstrap',
                  'type': 'cash',
                  'initial_balance': '1000000.00',
                  'cached_balance': '1000000.00',
                },
              ],
              'categories': const [],
              'transactions': const [],
              'budgets': const [],
            },
          };
        }
        return {'success': true, 'data': <String, dynamic>{}};
      };

      final onlineReport = await syncEngine.synchronize(
        10,
        nowOverride: baseTime.add(const Duration(seconds: 12)),
      );

      expect(onlineReport.pushedCount, 1); // op-uuid-2 applied
      expect(onlineReport.conflictCount, 1); // op-uuid-1 conflicted
      expect(onlineReport.pulledCount, 1); // 1 tombstone applied
      expect(onlineReport.latestCursor, 20);

      // Verify tombstone deleted 'tx-to-be-deleted-by-tombstone' from local SQLite
      expect(
        await db.getTransactionByUuid('tx-to-be-deleted-by-tombstone'),
        isNull,
      );

      // Verify conflict was recorded in sync_conflicts table
      final conflicts = await db.getPendingConflicts(10);
      expect(conflicts.length, 1);
      expect(conflicts.first['entity_uuid'], 'tx-uuid-1');

      // 3. Resolve conflict by keeping local version on top of server_revision = 2
      await syncEngine.resolveConflictKeepLocal(
        familyId: 10,
        conflictRow: conflicts.first,
      );

      expect((await db.getPendingConflicts(10)).isEmpty, true);
      final resolvedTx = await db.getTransactionByUuid('tx-uuid-1');
      expect(resolvedTx?['revision'], 3);
      expect(resolvedTx?['sync_status'], 'synced');

      // 4. Verify Full Bootstrap Resynchronization updates cursor to 50
      final bootCursor = await syncEngine.bootstrapFullResync(10);
      expect(bootCursor, 50);
      expect(await db.getLastServerCursor(10), 50);
    });
  });

  group('PHASE 9 & 10 — Authentication, Router Guard, & 5-Tab Shell Navigation Tests', () {
    testWidgets('Unauthenticated user is redirected to LoginScreen and can log in to 5-tab Dashboard shell', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => db.close());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            secureStorageProvider.overrideWithValue(
              InMemorySecureStorageDataSource(),
            ),
            appDatabaseProvider.overrideWithValue(db),
            authRepositoryProvider.overrideWithValue(_TestAuthRepository()),
          ],
          child: const FamilyFinanceApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Masuk ke Akun'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'aryo@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'SecretPass123!',
      );
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      final bottomNav = find.byType(CustomBottomNavigation);
      expect(bottomNav, findsOneWidget);
      expect(
        find.descendant(of: bottomNav, matching: find.text('Home')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bottomNav, matching: find.text('Transaksi')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bottomNav, matching: find.text('Tambah')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bottomNav, matching: find.text('Laporan')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: bottomNav, matching: find.text('Keluarga')),
        findsOneWidget,
      );
    });
  });
}
