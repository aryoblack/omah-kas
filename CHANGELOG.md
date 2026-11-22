# Changelog — Family Finance

Seluruh perubahan penting pada proyek **Family Finance** dicatat di dalam dokumen ini mengikuti format [Keep a Changelog](https://keepachangelog.com/id-ID/1.0.0/).

---

## [1.0.0] — 2026-11-22

### Phase 12 to Phase 14 — Financial Planning Modules, Security Hardening, & Release Preparation (2026-11-22)
#### Added
- **Phase 12 (Savings, Debts, Bills, Recurring Transactions, & Notifications)**:
  - `FinancialPlanningService`, `SavingsGoalController`, `DebtController`, `BillAndRecurringController`, `NotificationController`, `SavingsGoalPolicy`, `DebtPolicy`, dan `BillPolicy`.
  - Modul Target Tabungan (`/api/v1/savings-goals`, `/api/v1/savings-goals/{id}/entries`): Menautkan setoran/penarikan ke mutasi `transfer` antar-dompet agar tidak dihitung sebagai pengeluaran rumah tangga, serta menerbitkan notifikasi otomatis ketika target tabungan tercapai 100%.
  - Modul Utang & Piutang (`/api/v1/debts`, `/api/v1/debts/{id}/payments`): Pembaruan `remaining_amount` atomik, penautan transaksi buku besar, dan perlindungan kelebihan bayar (`DEBT_OVERPAYMENT_FORBIDDEN`).
  - Modul Tagihan & Transaksi Berulang (`/api/v1/bills`, `/api/v1/recurring-transactions`, `POST /api/v1/recurring-transactions/{id}/run`) serta Notifikasi (`/api/v1/notifications`, `/api/v1/notifications/{id}/read`, `/api/v1/notifications/read-all`).
  - Layar Flutter `FinancialPlanningScreen` (`/planning`) dengan 4 tab terintegrasi (`Tabungan`, `Utang & Piutang`, `Tagihan`, `Notifikasi`).
- **Phase 13 (Security Hardening)**:
  - Middleware global `SecurityHeadersAndSanitization` untuk sanitasi XSS pada input string dan penyuntikan header keamanan (`X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `X-XSS-Protection: 1; mode=block`, `Referrer-Policy`).
  - Rate Limiter produksi di `AppServiceProvider` (`throttle:auth` dan `throttle:api`).
- **Phase 14 (Testing, Backup, Deployment & Release Preparation)**:
  - `PlanningModulesAndHardeningTest` di backend Laravel.
  - `docs/DEPLOYMENT_AND_RELEASE.md`: Panduan deployment produksi, backup MySQL & private storage, perintah build rilis Android (`.aab`) dan iOS (`.ipa`), laporan audit bug/risiko, serta matriks kelulusan 10 skenario kritis.

### Phase 11 — Offline-First Synchronization Engine (2026-11-22)
#### Added
- **Backend Sync Engine (`SyncService` & `SyncController`)**:
  - `POST /api/v1/sync/register-device`: Pendaftaran perangkat sinkronisasi dan inisialisasi `sync_cursors`.
  - `POST /api/v1/sync/push`: Pemrosesan batch operasi outbox (`transaction`, `wallet`, `category`, `budget`) dengan pemeriksaan idempotensi per `operation_uuid`, isolasi *savepoint* non-blocking per operasi, dan deteksi konflik eksplisit (`base_revision < server_revision`) tanpa pernah menimpa data keuangan secara diam-diam.
  - `GET /api/v1/sync/pull`: Penarikan perubahan inkremental berbasis *monotonic server cursor* (`sync_operations.id`) dengan penyaringan ketat atas transaksi/dompet `private` milik anggota lain.
  - `POST /api/v1/sync/acknowledge`, `GET /api/v1/sync/status`, dan `GET /api/v1/sync/bootstrap` (*Full Resynchronization Snapshot*).
- **Flutter Offline-First Sync Engine (`AppDatabase`, `SyncEngine`, & `SyncConflictResolutionScreen`)**:
  - Perluasan `AppDatabase` (Drift SQLite) dengan tabel `local_budgets`, `sync_metadata`, `sync_conflicts`, proyeksi saldo dompet lokal instan saat offline (`applyLocalWalletBalanceDelta`), pemulihan operasi saat restart (`recoverInterruptedSyncOperations`), dan penjadwalan *exponential backoff retry* (`scheduleOutboxRetry`).
  - `SyncEngine`: Mengorkestrasi siklus push outbox, pull cursor monotonik, penerapan tombstone (`delete`), konfirmasi cursor (`acknowledge`), resolusi konflik (`resolveConflictAcceptServer` & `resolveConflictKeepLocal`), serta `bootstrapFullResync()`.
  - `SyncConflictResolutionScreen` (`/sync-center`): Antarmuka perbandingan berdampingan antara **"Versi Perangkat Ini"** dan **"Versi Server"** beserta tombol aksi sinkronisasi manual dan bootstrap ulang penuh.
- **Automated Tests**:
  - Backend: `OfflineSynchronizationTest` (32 backend test suites, 459 assertions lulus).
  - Mobile: `PHASE 11 — Offline-First Synchronization Engine Tests` di `mobile/test/widget_test.dart` (6 mobile test suites lulus, `flutter analyze` 0 issues).

### Phase 8 to Phase 10 — Flutter Foundation, Authentication, Onboarding, Wallets, Transactions, & Dashboard (2026-11-22)
#### Added
- **Phase 8 (Flutter Foundation & Design System)**:
  - Inisialisasi aplikasi Flutter `family_finance` di `mobile/` dengan paket `flutter_riverpod`, `go_router`, `dio`, `drift`, `drift_flutter`, `sqlite3_flutter_libs`, `flutter_secure_storage`, `local_auth`, `connectivity_plus`, `fl_chart`, `image_picker`, `intl`, dan `uuid`.
  - Design System Fintech (`AppColors` `#16A34A` Primary / `#0D9488` Secondary / `#DC2626` Expense / `#F59E0B` Warning, `AppTypography` Inter dengan *tabular figures*, `AppSpacing` radius `12-20px`, `AppTheme.lightTheme` & `AppTheme.darkTheme`).
  - `MoneyFormatter`: Utilitas aritmetika moneter berbasis integer minor-unit (sen) dan pemformatan Rupiah (`Rp 1.500.000`) tanpa pernah menggunakan *floating-point* untuk perhitungan uang.
  - Komponen UI reusable (`BalanceCard`, `IncomeExpenseCard`, `BudgetProgressCard`, `WalletCard`, `TransactionTile`, `SyncStatusIndicator`, `EmptyStateView`, `ErrorStateView`, `SkeletonLoadingList`) dan navigasi 5 tab `StatefulShellRoute.indexedStack` (`Home`, `Transaksi`, `Tambah`, `Laporan`, `Keluarga`).
- **Phase 9 (Flutter Authentication & Family Onboarding)**:
  - `SecureStorageDataSource` (`FlutterSecureStorageDataSource` & `InMemorySecureStorageDataSource`) untuk menyimpan Sanctum token, `activeFamilyId`, dan `deviceUuid` secara aman.
  - `ApiClient` (Dio) dengan injeksi otomatis header `Authorization: Bearer`, `X-Family-ID`, `X-Device-ID`, dan `X-Idempotency-Key` (UUIDv7).
  - `AuthRepositoryImpl`, `AuthNotifier`, `LoginScreen`, `RegisterScreen`, `FamilyOnboardingScreen` (Buat Keluarga Baru / Gabung Kode Undangan), dan `FamilyManagementScreen` (Daftar Anggota, Buat Kode Undangan, & *Family Switcher*).
- **Phase 10 (Flutter Wallet, Category, Transaction, Reports, & Dashboard Modules)**:
  - `AppDatabase` (Drift SQLite): Tabel lokal `local_wallets`, `local_categories`, `local_transactions`, dan `sync_outbox`.
  - `WalletAndCategoryRepository` & `WalletsScreen`: Daftar rekening & kategori, form tambah rekening, serta bottom sheet buku besar `wallet_entries` & rumus rekonsiliasi saldo.
  - `TransactionRepository`, `TransactionListScreen`, `TransactionFormScreen`, & `TransactionDetailScreen`: Pencatatan cepat `expense`, `income`, dan `transfer` (*local-first* ke SQLite + integrasi `/api/v1/transactions` & `/api/v1/transactions/transfer` + antrean `sync_outbox` saat offline), tampilan jejak `wallet_entries`, dan penghapusan transaksi dengan *Reversal Entry*.
  - `DashboardRepository`, `DashboardScreen`, & `ReportsScreen`: Integrasi penuh ke `/api/v1/dashboard` dan `/api/v1/reports/*` lengkap dengan grafik `fl_chart`.
  - Rangkaian pengujian otomatis di `mobile/test/widget_test.dart` (`flutter analyze` 0 issues; `flutter test` 5 test groups lulus 100%).

### Phase 7 — Budget Management (2026-11-22)
#### Added
- `BudgetService` & `BudgetPolicy`: Implementasi pengelolaan anggaran bulanan (`budgets`) dan alokasi kategori (`budget_details`), validasi khusus kategori pengeluaran (`BUDGET_REQUIRES_EXPENSE_CATEGORY`), validasi batas total alokasi (`BUDGET_DETAILS_EXCEED_TOTAL`), fitur salin anggaran dari periode sebelumnya (`copyFromPreviousPeriod`), serta kalkulasi realisasi anggaran satu-lintasan (`calculateBudgetProgress`).
- Perhitungan Realisasi & Ambang Batas Peringatan (`GET /api/v1/budgets/{budgetId}/progress`): Menghitung `budgeted_categories_spent`, `unbudgeted_categories_spent`, `total_actual_spent`, `total_remaining_amount`, `overall_utilization_percent`, serta status peringatan tiap kategori (`normal`, `warning` saat mencapai `alert_threshold_percent`, dan `exceeded` saat melampaui anggaran) tanpa pernah menghitung transaksi `transfer`, `income`, atau transaksi yang telah dihapus.
- `BudgetController`, `StoreBudgetRequest`, `UpdateBudgetRequest`, `CopyBudgetRequest`, `BudgetResource`, dan `BudgetDetailResource`.
- `BudgetManagementTest`: Pengujian Feature komprehensif untuk pembuatan anggaran, penolakan kategori pemasukan, penolakan alokasi melebihi total, agregasi pengeluaran aktual, pengecualian transfer & transaksi terhapus, fitur `POST /api/v1/budgets/copy-previous`, dan isolasi transaksi `private`.

### Phase 6 — Dashboard & Reports (2026-11-22)
#### Added
- `ReportService`: Mesin pelaporan dan analitik keuangan dengan optimasi query SQL satu-lintasan (`SUM(CASE WHEN ...)`), filter periode (`today`, `this_week`, `this_month`, `last_month`, `this_year`, `year`/`month`, dan `date_from`/`date_to` berdasarkan timezone keluarga), ringkasan saldo rekening (`total_included_balance` vs `total_all_balance`), deret waktu arus kas (`getCashflowSeries`), komposisi kategori (`getCategoryBreakdown`), dan laporan per anggota keluarga (`getMemberBreakdown`).
- `ReportExportService`: Ekspor laporan keuangan keluarga ke dokumen **PDF 1.4** (`GET /api/v1/reports/export/pdf`) dan **Excel/CSV UTF-8 BOM** (`GET /api/v1/reports/export/excel`) dengan pemeriksaan permission `report.export`.
- `DashboardController`, `ReportController`, dan `ReportFilterRequest`: Implementasi endpoint `/api/v1/dashboard`, `/api/v1/dashboard/cashflow`, `/api/v1/dashboard/categories`, `/api/v1/reports/summary`, `/api/v1/reports/income-expense`, `/api/v1/reports/cashflow`, `/api/v1/reports/categories`, `/api/v1/reports/wallets`, `/api/v1/reports/members`, serta rute *nested* `/api/v1/families/{family}/dashboard` dan `/api/v1/families/{family}/reports/*`.
- `DashboardAndReportTest`: Pengujian Feature komprehensif yang membuktikan transaksi `transfer` tidak pernah menambah pemasukan/pengeluaran, dompet `is_excluded_from_total` dipisahkan dari saldo utama, transaksi dan dompet `private` tidak pernah bocor dalam angka agregat maupun laporan anggota kepada pengguna tanpa izin, serta validasi permission `report.view` dan `report.export`.

### Phase 5 — Transactions & Financial Ledger (2026-11-22)
#### Added
- `LedgerService`: Diperluas dengan `lockWalletsInOrder()` (penguncian terurut berdasarkan `id ASC` untuk mencegah deadlock pada transfer silang), `applyTransactionEntries()` (`income` -> 1 credit, `expense` -> 1 debit, `transfer` -> 1 debit asal + 1 credit tujuan), `reverseActiveTransactionEntries()` (pembuatan entri `reversal` immutable dengan `reversed_entry_id`), dan endpoint rekonsiliasi `POST /api/v1/wallets/{walletId}/reconcile`.
- `VerifyIdempotencyKey` middleware (`idempotency`): Mencegah duplikasi transaksi pada pengiriman ulang `X-Idempotency-Key` yang sama (`X-Idempotent-Replay: true`) dan menolak penyalahgunaan kunci yang sama untuk payload berbeda (`409 IDEMPOTENCY_KEY_PAYLOAD_MISMATCH`).
- `TransactionService` & `TransactionController`: Implementasi lengkap `GET /api/v1/transactions`, `POST /api/v1/transactions`, `POST /api/v1/transactions/transfer`, `GET /api/v1/transactions/{uuid}`, `PUT /api/v1/transactions/{uuid}` (koreksi atomik dengan reversal + replacement entries), `DELETE /api/v1/transactions/{uuid}` (soft-delete + reversal entry + sync tombstone), dan `POST /api/v1/transactions/{uuid}/restore` (pemulihan transaksi + replacement entry).
- Lampiran Bukti Transaksi Privat: `POST /api/v1/transactions/{uuid}/attachments` dan `GET /api/v1/attachments/{uuid}/download` pada disk `private` dengan checksum SHA-256 dan verifikasi `TransactionPolicy`.
- `TransactionPolicy`, `StoreTransactionRequest`, `StoreTransferRequest`, `UpdateTransactionRequest`, `UploadTransactionAttachmentRequest`, `TransactionResource`, dan `TransactionAttachmentResource`.
- `TransactionAndLedgerTest`: Pengujian komprehensif untuk perhitungan saldo `income`, `expense`, `transfer`, edit lintas dompet, delete, restore, idempotensi, rekonsiliasi, audit logs, dan isolasi privasi transaksi & lampiran.

### Phase 4 — Wallet & Category Management (2026-11-22)
#### Added
- Migrasi `2026_11_22_000700_add_visibility_and_owner_to_wallets_table`: Menambahkan `visibility` (`shared`, `private`) dan `owner_user_id` pada tabel `wallets` beserta `scopeVisibleToMember` pada model `Wallet`.
- `LedgerService`: Mengimplementasikan perhitungan saldo otoritatif (`Saldo = Initial Balance + Total Credit - Total Debit`), `recordEntry()` dengan `lockForUpdate()`, dan `reconcileWallet()`.
- `WalletService` & `WalletController`: CRUD rekening/dompet terpaginasi (`GET /api/v1/wallets`, `POST /api/v1/wallets`, `GET /api/v1/wallets/{id}`, `PUT /api/v1/wallets/{id}`, `DELETE /api/v1/wallets/{id}`), pemeriksaan saldo & rekonsiliasi (`GET /api/v1/wallets/{id}/balance`), serta riwayat mutasi buku besar terpaginasi (`GET /api/v1/wallets/{id}/entries`). Menolak mutasi langsung `cached_balance`, `balance`, atau pengubahan `initial_balance` setelah rekening dibuat.
- `CategoryService` & `CategoryController`: CRUD kategori `income` dan `expense` terpaginasi (`GET /api/v1/categories`, `POST /api/v1/categories`, `GET /api/v1/categories/{id}`, `PUT /api/v1/categories/{id}`, `DELETE /api/v1/categories/{id}`) dengan proteksi kategori sistem (`is_system`) dan pencegahan duplikasi nama kategori per keluarga.
- `WalletPolicy`, `CategoryPolicy`, `StoreWalletRequest`, `UpdateWalletRequest`, `StoreCategoryRequest`, `UpdateCategoryRequest`, `WalletResource`, `WalletEntryResource`, dan `CategoryResource`.
- `WalletAndCategoryTest`: Pengujian Feature komprehensif untuk CRUD rekening, integrasi ledger, larangan mutasi saldo langsung, visibilitas dompet pribadi (`private`), isolasi antar-keluarga, dan CRUD kategori.

### Phase 3 — Authentication & Family Management (2026-11-22)
#### Added
- `AuthService` & `AuthController`: Implementasi `POST /api/v1/auth/register` (dengan pendaftaran perangkat otomatis & pembuatan keluarga awal opsional), `POST /api/v1/auth/login`, `POST /api/v1/auth/logout`, `POST /api/v1/auth/logout-all`, `GET /api/v1/auth/me`, `PUT /api/v1/auth/profile`, `POST /api/v1/auth/forgot-password`, dan `POST /api/v1/auth/reset-password` (otomatis mencabut token Sanctum lama).
- `FamilyService` & `FamilyController`: Implementasi `GET /api/v1/families`, `POST /api/v1/families` (otomatis men-*seed* 17 kategori default berbahasa Indonesia khusus keluarga tersebut), `GET /api/v1/families/{id}`, `PUT /api/v1/families/{id}`, `POST /api/v1/families/{id}/switch` (*family switching*), `GET /api/v1/families/{id}/roles`, `GET /api/v1/families/{id}/members`, `PUT /api/v1/families/{id}/members/{memberId}`, `DELETE /api/v1/families/{id}/members/{memberId}`, `POST /api/v1/families/{id}/invitations` (menyimpan SHA-256 `invitation_code_hash`), dan `POST /api/v1/invitations/accept`.
- `FamilyPolicy` & middleware `ResolveFamilyContext` (`family.context`) untuk memastikan isolasi data multi-keluarga berbasis verifikasi server.
- `AuditLogService` dengan sanitasi field sensitif (`password`, `token`, `invitation_code`) untuk merekam jejak audit ke tabel `activity_logs`.
- Form Requests (`RegisterRequest`, `LoginRequest`, `UpdateProfileRequest`, `ForgotPasswordRequest`, `ResetPasswordRequest`, `StoreFamilyRequest`, `UpdateFamilyRequest`, `InviteFamilyMemberRequest`, `AcceptFamilyInvitationRequest`, `UpdateFamilyMemberRequest`) dan API Resources (`UserResource`, `DeviceResource`, `FamilyResource`, `FamilyMemberResource`, `FamilyRoleResource`, `FamilyInvitationResource`).
- `AuthAndFamilyManagementTest`: Pengujian Feature lengkap untuk alur autentikasi, reset password, undangan, kedaluwarsa undangan, RBAC, dan isolasi data antar-keluarga.

### Phase 2 — Backend Foundation (2026-11-22)
#### Added
- Inisialisasi repositori Git root (`.gitignore`) dan proyek **Laravel 13 (`v13.43.0`)** + **Laravel Sanctum (`v4.5.0`)** di dalam `backend/`.
- Konfigurasi `.env`, `.env.example`, `config/app.php`, `config/filesystems.php` (disk `private`), dan `phpunit.xml` (MySQL 8.0 `family_finance` dan `family_finance_test`, timezone `Asia/Jakarta`, locale `id`, currency `IDR`).
- 7 file migrasi bertahap yang membentuk seluruh 27 tabel bisnis, buku besar (`wallet_entries`), RBAC keluarga, dan sinkronisasi dengan `BIGINT` PK, `UUID` (UUIDv7), `DECIMAL(18,2)`, dan kebijakan `ON DELETE RESTRICT`.
- 24 Eloquent Models lengkap dengan relasi, traits (`HasUuid`, `BelongsToFamily`), query scope privasi (`scopeVisibleToMember`), proteksi *immutability* pada `WalletEntry`, dan 8 PHP Backed Enums.
- `FamilyRolePermissionSeeder` (4 peran sistem: `owner`, `admin`, `member`, `viewer` + 25 permission granular) dan `DefaultCategorySeeder` (6 kategori pemasukan & 11 kategori pengeluaran Bahasa Indonesia).
- `FinancialMathService` berbasis `bcmath` yang menolak input `float` untuk mencegah galat presisi moneter.
- Standar respons JSON `ApiResponse`, `BusinessRuleException`, global JSON exception handler di `bootstrap/app.php`, dan endpoint `GET /api/v1/health`.
- Pengujian otomatis `FinancialMathServiceTest` (Unit) dan `BackendFoundationTest` (Feature).

### Phase 1 — Project Initialization & Architectural Documentation (2026-11-22)
#### Added
- Pemeriksaan environment dan verifikasi kesiapan toolchain pengembangan (PHP 8.3.29, Composer 2.2.32, MySQL 8.0.30, Flutter 3.35.3, Dart 3.9.2, Git 2.45.1).
- `docs/SRS.md`: Spesifikasi kebutuhan fungsional & non-fungsional mencakup 20 modul backend/mobile, aturan buku besar (`wallet_entries`), *reversal entries*, serta privasi `shared` vs `private`.
- `docs/ERD.md`: Diagram Entitas-Relasi lengkap untuk 27 tabel database server (MySQL 8.0) termasuk RBAC keluarga, immutable financial ledger, dan sinkronisasi.
- `docs/DATABASE.md`: Spesifikasi skema database rinci dengan `BIGINT` PK, `UUID` lintas perangkat, `DECIMAL(18,2)`, ISO 4217 currency, timezone keluarga, indeks komposit, dan kebijakan `ON DELETE RESTRICT` untuk perlindungan histori keuangan.
- `docs/API_SPECIFICATION.md`: Kontrak lengkap REST API `/api/v1` (Authentication, Family, Invitations, Dashboard, Wallets & Ledger Entries, Transactions & Transfers, Budgets, Savings Goals, Debts, Bills, Recurring Transactions, Reports & PDF/Excel Export, serta 5 endpoint Sync).
- `docs/ARCHITECTURE.md`: Desain arsitektur Modular Monolith Laravel dan Feature-Based Clean Architecture Flutter beserta spesifikasi Design System fintech.
- `docs/SYNC_DESIGN.md`: Desain arsitektur *Offline-First* menggunakan Drift SQLite, antrean sinkronisasi non-blocking, *monotonic server cursor*, pemeriksaan idempotensi (`idempotency_keys`), bootstrap/resync, dan resolusi konflik eksplisit.
- `docs/DEVELOPMENT_ROADMAP.md`: Rencana implementasi bertahap dalam 14 Fase terverifikasi.
- `README.md`: Dokumentasi utama proyek, arsitektur, struktur workspace, dan panduan navigasi dokumen.
