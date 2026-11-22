# Peta Jalan Pengembangan (DEVELOPMENT_ROADMAP) — Family Finance

Pengembangan **Family Finance** dijalankan secara bertahap, terukur, dan terverifikasi dalam **14 Fase** sesuai standar rekayasa perangkat lunak produksi. Setiap fase wajib melewati pemeriksaan *formatter*, *static analysis*, dan *automated tests* sebelum beralih ke fase berikutnya.

---

## Ringkasan 14 Fase Pengembangan

### PHASE 1: Project Initialization & Documentation (SELESAI)
- [x] Analisis environment & verifikasi seluruh toolchain (PHP 8.3.29, Composer 2.2.32, MySQL 8.0.30, Flutter 3.35.3, Dart 3.9.2, Git 2.45.1).
- [x] Pemeriksaan struktur folder workspace (`e:\laragon\www\family-finance`).
- [x] Penyusunan dokumen `docs/SRS.md`.
- [x] Penyusunan dokumen `docs/ERD.md`.
- [x] Penyusunan dokumen `docs/DATABASE.md`.
- [x] Penyusunan dokumen `docs/API_SPECIFICATION.md`.
- [x] Penyusunan dokumen `docs/ARCHITECTURE.md`.
- [x] Penyusunan dokumen `docs/SYNC_DESIGN.md`.
- [x] Penyusunan dokumen `docs/DEVELOPMENT_ROADMAP.md`.
- [x] Penyusunan dokumen `README.md` dan `CHANGELOG.md`.
- [x] Penyusunan Implementation Plan & identifikasi risiko teknis.

### PHASE 2: Backend Foundation (SELESAI)
- [x] Inisialisasi proyek Laravel di dalam folder `backend/` dan repositori Git root.
- [x] Konfigurasi environment (`.env`, `.env.example`), database MySQL (`family_finance` & `family_finance_test`), timezone default `Asia/Jakarta`, dan format respons JSON standar (`/api/v1`).
- [x] Pembuatan seluruh migrasi database (27 tabel utama dengan `BIGINT` PK, `UUID` lintas perangkat, `DECIMAL(18,2)`, dan `ON DELETE RESTRICT`), Eloquent Models, Relationships, Enums, dan Seeders (`FamilyRolePermissionSeeder` & `DefaultCategorySeeder`).
- [x] Implementasi `FinancialMathService` (`bcmath`), `ApiResponse` standar, `BusinessRuleException`, global API exception handler, dan `/api/v1/health` endpoint.
- [x] Pengujian fondasi backend (PHPUnit: 12 tests, 84 assertions LULUS; Laravel Pint LULUS).

### PHASE 3: Authentication & Family Management (SELESAI)
- [x] Migrasi tabel `users`, `personal_access_tokens`, `devices`, `families`, `family_roles`, `family_permissions`, `family_role_permissions`, `family_members`, `family_invitations`, dan `activity_logs`.
- [x] Seeder untuk 4 peran default (`owner`, `admin`, `member`, `viewer`) beserta matriks `family_permissions`.
- [x] Implementasi endpoint Authentication (`POST /auth/register`, `POST /auth/login`, `POST /auth/logout`, `POST /auth/logout-all`, `GET /auth/me`, `PUT /auth/profile`, `POST /auth/forgot-password`, `POST /auth/reset-password`) dan manajemen `devices`.
- [x] Implementasi endpoint Family Management (`GET /families`, `POST /families`, `GET /families/{id}`, `PUT /families/{id}`, `POST /families/{id}/switch`, `GET /families/{id}/roles`, `POST /families/{id}/invitations`, `GET /families/{id}/members`, `PUT /families/{id}/members/{memberId}`, `DELETE /families/{id}/members/{memberId}`, `POST /invitations/accept`), *family switching*, dan pengeluaran anggota.
- [x] Implementasi Laravel Policies (`FamilyPolicy`), `AuditLogService`, dan middleware isolasi `ResolveFamilyContext`.
- [x] Automated Feature Tests untuk autentikasi, password reset, undangan, RBAC, dan isolasi antar-keluarga.

### PHASE 4: Wallet & Category Management (SELESAI)
- [x] Migrasi tabel `wallets` (termasuk `visibility` dan `owner_user_id`) dan `categories`.
- [x] Seeder kategori pemasukan dan pengeluaran default berbahasa Indonesia.
- [x] Implementasi `LedgerService` (`calculateBalanceSummary`, `reconcileWallet`, `recordEntry`) dengan rumus `Saldo = Initial Balance + Total Credit - Total Debit` dan larangan mutasi saldo langsung.
- [x] Implementasi CRUD Wallet (`GET /wallets`, `POST /wallets`, `GET /wallets/{id}`, `PUT /wallets/{id}`, `DELETE /wallets/{id}`, `GET /wallets/{id}/balance`, `GET /wallets/{id}/entries`) dan Category (`GET /categories`, `POST /categories`, `GET /categories/{id}`, `PUT /categories/{id}`, `DELETE /categories/{id}`) lengkap dengan `WalletPolicy`, `CategoryPolicy`, API Resource, dan pagination.
- [x] Automated Feature Tests untuk manajemen rekening/dompet, visibilitas `shared` vs `private`, integrasi ledger, dan kategori.

### PHASE 5: Transactions & Financial Ledger (`wallet_entries`) (SELESAI)
- [x] Migrasi tabel `transactions`, `wallet_entries` (*immutable ledger*), dan `transaction_attachments`.
- [x] Implementasi `LedgerService` dengan rumus `Saldo = Initial Balance + Total Credit - Total Debit`, deterministic row-level locking (`lockWalletsInOrder`), *reversal entry* (`reverseActiveTransactionEntries`) saat koreksi/hapus, *replacement entry* (`applyTransactionEntries`), dan *reconciliation service* (`POST /wallets/{id}/reconcile`).
- [x] Implementasi `VerifyIdempotencyKey` middleware (`X-Idempotency-Key` & tabel `idempotency_keys`) untuk mencegah duplikasi transaksi dan pemotongan saldo ganda.
- [x] Implementasi endpoint Transactions (`GET /transactions`, `POST /transactions`, `POST /transactions/transfer`, `GET /transactions/{uuid}`, `PUT /transactions/{uuid}`, `DELETE /transactions/{uuid}`, `POST /transactions/{uuid}/restore`) dan `GET /wallets/{id}/entries`.
- [x] Implementasi dukungan visibilitas `shared` vs `private`, `TransactionPolicy`, pencatatan `sync_operations` & `activity_logs`, serta unggah/unduh lampiran transaksi privat (`POST /transactions/{uuid}/attachments`, `GET /attachments/{uuid}/download`).
- [x] Automated Unit & Feature Tests (`TransactionAndLedgerTest`) untuk integritas ledger, atomisitas transfer, koreksi/reversal/restore transaksi, idempotensi, rekonsiliasi saldo, dan isolasi transaksi `private`.

### PHASE 6: Dashboard & Reports (SELESAI)
- [x] Implementasi `ReportService` & `ReportExportService` dengan agregasi SQL teroptimasi (`SUM(CASE WHEN ...)` dalam satu query memanfaatkan indeks komposit `idx_tx_family_date` & `idx_tx_family_visibility`).
- [x] Implementasi endpoint Dashboard (`GET /dashboard`, `GET /dashboard/cashflow`, `GET /dashboard/categories`) mencakup total saldo, pemasukan, pengeluaran, sisa anggaran, progres tabungan, kategori pengeluaran, transaksi terbaru, dan status cursor sinkronisasi.
- [x] Implementasi endpoint Reports (`GET /reports/summary`, `GET /reports/income-expense`, `GET /reports/cashflow`, `GET /reports/categories`, `GET /reports/wallets`, `GET /reports/members`, `GET /reports/export/pdf`, `GET /reports/export/excel`) lengkap dengan filter periode (`today`, `this_week`, `this_month`, `last_month`, `this_year`, `year`+`month`, `date_from`+`date_to`).
- [x] Pastikan transaksi `transfer` tidak pernah dihitung sebagai pemasukan maupun pengeluaran, dan transaksi/dompet `private` disaring sesuai hak akses (`report.view`, `report.export`, `transaction.view_private`).
- [x] Automated Feature Tests (`DashboardAndReportTest`) untuk akurasi agregasi dashboard, laporan, laporan anggota, isolasi privasi, dan ekspor PDF/Excel.

### PHASE 7: Budget Management (SELESAI)
- [x] Migrasi tabel `budgets` dan `budget_details`.
- [x] Implementasi `BudgetPolicy` (`budget.view`, `budget.manage`) dan `BudgetService` (`createBudget`, `updateBudget`, `deleteBudget`, `copyFromPreviousPeriod`, `calculateBudgetProgress`).
- [x] Implementasi endpoint Budgets (`GET /budgets`, `POST /budgets`, `POST /budgets/copy-previous`, `GET /budgets/{id}`, `PUT /budgets/{id}`, `DELETE /budgets/{id}`, `GET /budgets/{id}/progress`).
- [x] Pastikan perhitungan pemakaian anggaran hanya menghitung pengeluaran (`expense`) valid pada periode terkait (tidak pernah menghitung `transfer`, `income`, atau transaksi yang telah dihapus), menghitung pengeluaran pada kategori tak teranggarkan (`unbudgeted_categories_spent`), sisa anggaran (`remaining_amount`), serta ambang peringatan (`alert_threshold_percent` -> `normal`, `warning`, `exceeded`).
- [x] Automated Unit & Feature Tests (`BudgetManagementTest`) untuk kalkulasi anggaran, penyalinan periode sebelumnya, dan isolasi privasi.

### PHASE 8: Flutter Foundation & Design System (SELESAI)
- [x] Inisialisasi proyek Flutter di dalam folder `mobile/` dengan arsitektur *Feature-Based Clean Architecture*.
- [x] Konfigurasi package inti (`flutter_riverpod`, `go_router`, `dio`, `drift`, `drift_flutter`, `flutter_secure_storage`, `fl_chart`, `connectivity_plus`, `image_picker`, `local_auth`, `intl`, `uuid`).
- [x] Implementasi Design System fintech (`AppTheme` Light & Dark, `AppColors` `#16A34A` / `#0D9488`, tipografi `Inter` dengan *tabular figures*, `AppSpacing`, border radius `12-20px`, dan `MoneyFormatter` integer minor-unit arithmetic).
- [x] Pembuatan komponen reusable (`BalanceCard`, `IncomeExpenseCard`, `TransactionTile`, `WalletCard`, `BudgetProgressCard`, `SyncStatusIndicator`, `SkeletonLoadingList`, `EmptyStateView`, `ErrorStateView`) dan kerangka *Bottom Navigation* 5 tab (`Home`, `Transaksi`, `Tambah`, `Laporan`, `Keluarga`).
- [x] Widget & Unit Tests untuk komponen fondasi Flutter.

### PHASE 9: Flutter Authentication & Family Onboarding (SELESAI)
- [x] Implementasi penyimpanan token aman dengan `flutter_secure_storage` (`SecureStorageDataSource`), Dio `ApiClient` dengan interceptor Bearer token, `X-Family-ID`, `X-Device-ID`, dan `X-Idempotency-Key`.
- [x] Implementasi layar `LoginScreen`, `RegisterScreen`, `FamilyOnboardingScreen` (Buat Keluarga Baru / Gabung Kode Undangan), dan `FamilyManagementScreen` (Daftar Anggota, Buat Kode Undangan, & *Family Switcher*).
- [x] Widget & Repository Tests untuk alur autentikasi dan keluarga.

### PHASE 10: Flutter Wallet & Transaction Modules (SELESAI)
- [x] Implementasi layar `WalletsScreen` (Daftar Rekening/Dompet & Kategori, Detail Buku Besar `wallet_entries` & Rekonsiliasi Saldo, serta Form Tambah Rekening).
- [x] Implementasi layar `DashboardScreen` (`Home`), `TransactionListScreen` dengan filter tipe (`Semua`, `Pemasukan`, `Pengeluaran`, `Transfer`), `TransactionFormScreen` (`Income`, `Expense`, `Transfer`, visibilitas `Shared`/`Private`), `TransactionDetailScreen` (Detail Transaksi, Jejak `wallet_entries`, dan Hapus Transaksi dengan Reversal Entry), serta `ReportsScreen` dengan grafik `fl_chart`.
- [x] Integrasi langsung ke Laravel API (`/api/v1`) dengan *local-first caching* dan `sync_outbox` di Drift SQLite (`AppDatabase`).
- [x] Widget, Drift SQLite, & Unit Tests untuk modul dompet, transaksi, dan dashboard (`flutter analyze` 0 issues; `flutter test` semua lulus).

### PHASE 11: Offline Database & Synchronization Engine (SELESAI)
- [x] Implementasi penuh 6 endpoint backend `/api/v1/sync/register-device`, `/sync/push`, `/sync/pull`, `/sync/acknowledge`, `/sync/status`, dan `/sync/bootstrap` di `SyncService` & `SyncController`.
- [x] Implementasi skema database lokal **Drift (SQLite)** lengkap dengan `local_wallets`, `local_categories`, `local_transactions`, `local_budgets`, proyeksi saldo lokal (`applyLocalWalletBalanceDelta`), `sync_outbox` (dengan `retry_count` & `next_retry_at`), `sync_metadata` (`last_server_cursor`), dan `sync_conflicts`.
- [x] Implementasi `SyncEngine` di Flutter: *local-first write*, *push queue processor*, *monotonic cursor pull*, *acknowledge*, *bootstrap/full resync*, *exponential backoff retry* ($\min(300, 2^{\text{retry}} \times 5)$ detik), *tombstone deletion*, *restart recovery* (`recoverInterruptedSyncOperations`), dan layar **Resolusi Konflik Eksplisit** (`SyncConflictResolutionScreen`).
- [x] Automated Backend (`OfflineSynchronizationTest`) & Flutter Tests (`PHASE 11 — Offline-First Synchronization Engine Tests`) untuk pembuatan transaksi offline, idempotensi duplikasi, koneksi terputus & retry, tombstones, resolusi konflik, dan sinkronisasi ulang penuh.

### PHASE 12: Savings, Debts, Bills, & Notifications (SELESAI)
- [x] Implementasi `FinancialPlanningService`, `SavingsGoalPolicy`, `DebtPolicy`, `BillPolicy`, `SavingsGoalController`, `DebtController`, `BillAndRecurringController`, dan `NotificationController`.
- [x] Implementasi API untuk `savings_goals` & `savings_entries` (menautkan kontribusi antar-dompet sebagai `transfer` internal agar tidak dihitung sebagai pengeluaran rumah tangga, plus notifikasi otomatis saat target tercapai 100%).
- [x] Implementasi API untuk `debts` & `debt_payments` (dengan perlindungan kelebihan bayar `DEBT_OVERPAYMENT_FORBIDDEN` dan penautan transaksi ledger).
- [x] Implementasi API untuk `bills`, `recurring_transactions` (beserta endpoint eksekusi `POST /api/v1/recurring-transactions/{id}/run`), dan `notifications` (`GET /notifications`, `POST /notifications/{id}/read`, `POST /notifications/read-all`).
- [x] Implementasi layar UI/UX Flutter `FinancialPlanningScreen` (`/planning`) dengan 4 tab (`Tabungan`, `Utang & Piutang`, `Tagihan`, `Notifikasi`).
- [x] Automated Backend & Flutter Tests untuk tabungan, utang/piutang, tagihan, transaksi berulang, dan notifikasi.

### PHASE 13: Security Hardening (SELESAI)
- [x] Implementasi *rate limiting* khusus (`throttle:auth` 10 req/menit per email+IP dan `throttle:api` 120 req/menit per user) di `AppServiceProvider` dan `routes/api.php`.
- [x] Implementasi middleware `SecurityHeadersAndSanitization` untuk proteksi XSS (sanitasi input teks non-password) serta injeksi security headers (`X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `X-XSS-Protection`, `Referrer-Policy`).
- [x] Audit validasi unggahan file privat (`mimes:jpg,jpeg,png,webp,pdf`, maks 5 MB, SHA-256 checksum, disk `private`), pencabutan sesi perangkat (`devices`), serta sanitasi field sensitif pada `AuditLogService`.

### PHASE 14: Testing & Release Preparation (SELESAI)
- [x] Eksekusi penuh seluruh suite pengujian Backend (PHPUnit: 35 tests, 507 assertions LULUS 100%) dan Mobile (Flutter Analyze: 0 issues; Flutter Test: 6 test suites LULUS 100%).
- [x] Penyusunan dokumen `docs/DEPLOYMENT_AND_RELEASE.md` (panduan deployment produksi Laravel, backup & PITR MySQL, build release Android `.aab` & iOS `.ipa`, log resolusi bug, dan matriks verifikasi 10 skenario kritis).
- [x] Rekonsiliasi akhir seluruh dokumentasi teknis dan `CHANGELOG.md`.
