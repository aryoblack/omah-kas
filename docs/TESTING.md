# Strategi Pengujian (Testing) — Family Finance

## 1. Filosofi Pengujian

Sebagai aplikasi keuangan keluarga, setiap aturan bisnis moneter, batasan otorisasi antar-keluarga, visibilitas transaksi pribadi, dan idempotensi sinkronisasi **wajib** dibuktikan dengan pengujian otomatis (*automated tests*) sebelum suatu fase dinyatakan selesai.

---

## 2. Pengujian Backend Laravel (`backend/tests/`)

Menggunakan **PHPUnit / Pest** dengan database pengujian terisolasi (`RefreshDatabase`).

### 2.1 Unit Tests (`tests/Unit/`)
- **`FinancialMathServiceTest`**: Memastikan operasi penjumlahan, pengurangan, perbandingan, dan persentase menggunakan `bcmath` bebas dari galat *floating-point*.
- **`WalletBalanceCalculatorTest`**: Memastikan rumus `Opening Balance + Valid Income - Valid Expense + Incoming Transfer - Outgoing Transfer` akurat dan mengabaikan transaksi yang telah dihapus (*soft-deleted*).
- **`BudgetUtilizationCalculatorTest`**: Memastikan hanya transaksi `expense` valid pada bulan & kategori terkait yang dihitung; `income` dan `transfer` diabaikan.

### 2.2 Feature & Integration Tests (`tests/Feature/Api/V1/`)
- **`AuthenticationTest`**: Registrasi, login, pencatatan `user_devices`, `me`, `logout`, dan `logout-all`.
- **`FamilyIsolationTest`**: Memastikan Pengguna A (Keluarga A) mendapatkan HTTP `403`/`404` saat mencoba mengakses dompet, transaksi, anggaran, tabungan, utang, laporan, atau stream sinkronisasi milik Keluarga B.
- **`RoleAndPermissionAuthorizationTest`**:
  - `Viewer` ditolak (`403`) saat mencoba membuat, mengubah, atau menghapus transaksi, dompet, anggaran, tabungan, maupun utang.
  - `Member` hanya dapat mengubah transaksi miliknya sendiri dan sesuai izin granularnya.
- **`TransactionPrivacyTest`**:
  - Transaksi `private` milik Anggota A tidak muncul pada daftar transaksi, detail transaksi, ringkasan dashboard, laporan arus kas, laporan kategori, maupun `/sync/pull` milik Anggota B yang tidak memiliki `can_view_private_transactions`.
- **`WalletTransferAtomicityTest`**:
  - Transfer antar-dompet mengurangi saldo dompet sumber dan menambah saldo dompet tujuan dengan nominal yang sama persis dalam satu transaksi atomik.
  - Transfer dengan dompet sumber dan tujuan yang sama ditolak (`422`).
  - Transfer **tidak menambah** total pemasukan keluarga dan **tidak menambah** total pengeluaran keluarga pada laporan.
- **`DebtPaymentConsistencyTest`**:
  - Pembayaran cicilan mengurangi `remaining_amount` secara akurat dan menolak pembayaran yang melebihi `remaining_amount` (*overpayment protection*).
- **`SyncIdempotencyAndConflictTest`**:
  - Mengirim payload `/api/v1/sync/push` dua kali dengan `idempotency_key` yang sama tidak menggandakan transaksi dan tidak mengubah saldo dompet dua kali.
  - Mengirim perubahan dengan `base_version` yang lebih lama dari `server_version` mengembalikan status `conflict` beserta data versi server tanpa menimpa record di server.
  - Menghapus transaksi menghasilkan *tombstone* (`operation = 'delete'`) pada `/api/v1/sync/pull` dengan cursor monotonik yang benar.

---

## 3. Pengujian Aplikasi Mobile Flutter (`mobile/test/`)

### 3.1 Unit & Domain Tests
- Pengujian formatter mata uang `IDR` (`Rp`), kalkulator anggaran lokal, dan validator transaksi (`income`, `expense`, `transfer`).

### 3.2 Local Database & Repository Tests (Drift In-Memory SQLite)
- **`OfflineTransactionPersistenceTest`**: Membuat transaksi saat offline menyimpan baris ke `local_transactions`, memperbarui `local_wallets.cached_balance`, dan menambahkan operasi `pending` ke `sync_outbox` secara atomik.
- **`RestartRecoveryTest`**: Mensimulasikan penutupan dan pembukaan ulang koneksi database lokal; memastikan transaksi offline dan antrean `sync_outbox` tetap utuh.

### 3.3 Sync Engine & Conflict Resolution Tests
- **`SyncPushPullEngineTest`**: Memastikan operasi `pending` di `sync_outbox` dikirim secara berurutan, status berubah menjadi `synced`, dan `last_server_cursor` diperbarui saat `/sync/pull`.
- **`exponentialBackoffRetryTest`**: Memastikan kegagalan jaringan menjadwalkan ulang *retry* tanpa menghapus data lokal.
- **`ConflictDetectionAndResolutionTest`**: Memastikan respons `conflict` dari server disimpan ke tabel `sync_conflicts` tanpa membuang perubahan lokal, dan pengguna dapat memilih mempertahankan versi lokal atau versi server.

### 3.4 Widget Tests
- Menguji komponen desain utama (`BalanceCard`, `IncomeExpenseCard`, `TransactionTile`, `WalletCard`, `BudgetProgressCard`, `SyncStatusIndicator`, `EmptyState`, `ErrorState`, `LoadingState`) dan alur form tambah transaksi dalam Bahasa Indonesia.

---

## 4. Sepuluh Skenario Kritis Wajib Lulus (Mandatory Acceptance Criteria)

| No | Skenario Kritis | Jenis Pengujian |
| :---: | :--- | :--- |
| 1 | User A tidak dapat mengakses data Keluarga B pada endpoint mana pun | Feature Test (Laravel) |
| 2 | Peran `Viewer` tidak dapat membuat, mengubah, atau menghapus transaksi | Feature Test (Laravel & Flutter) |
| 3 | Transaksi `private` tidak bocor ke anggota lain melalui daftar, laporan, atau sync | Feature Test (Laravel) |
| 4 | Transaksi `transfer` tidak menambah pemasukan keluarga | Feature & Unit Test |
| 5 | Transaksi `transfer` tidak menambah pengeluaran atau pemakaian anggaran keluarga | Feature & Unit Test |
| 6 | Request sinkronisasi duplikat tidak menggandakan transaksi atau mutasi saldo | Feature Test (Sync Idempotency) |
| 7 | Transaksi offline tetap bertahan setelah aplikasi ditutup dan dibuka kembali | Drift Database Test (Flutter) |
| 8 | Penghapusan record tersinkronisasi dengan benar melalui *tombstone* | Feature & Sync Engine Test |
| 9 | Sinkronisasi yang gagal dapat dicoba kembali (*retry*) hingga berhasil | Sync Engine Test (Flutter) |
| 10 | Perubahan keuangan yang berkonflik tidak pernah ditimpa atau dibuang secara diam-diam | Feature & Conflict Resolution Test |
