# Panduan Deployment Produksi, Backup, & Persiapan Rilis (Android/iOS) — Family Finance

Dokumen ini mencakup prosedur **Deployment Produksi Backend Laravel**, **Strategi Backup & Pemulihan Database (Disaster Recovery)**, **Persiapan Build & Rilis Aplikasi Mobile (Android & iOS)**, serta **Checklist Kesiapan Rilis (Release Readiness Checklist)**.

---

## 1. Deployment Produksi Backend Laravel (`backend/`)

### 1.1 Spesifikasi Server Minimum
- **OS**: Ubuntu 22.04 / 24.04 LTS (64-bit)
- **Web Server**: Nginx dengan TLS 1.3 (HTTPS wajib)
- **Runtime**: PHP `8.3+` (FPM) dengan ekstensi `bcmath`, `pdo_mysql`, `intl`, `mbstring`, `openssl`, `gd`, `zip`, `opcache`.
- **Database**: MySQL `8.0+` (InnoDB, `utf8mb4_unicode_ci`, mode `STRICT_TRANS_TABLES,NO_ENGINE_SUBSTITUTION`).
- **Process Manager**: Supervisor (untuk queue worker Laravel dan scheduler cron).

### 1.2 Konfigurasi `.env` Produksi
```dotenv
APP_NAME="Family Finance API"
APP_ENV=production
APP_KEY=base64:<GENERATED_32_BYTE_PRODUCTION_KEY>
APP_DEBUG=false
APP_TIMEZONE=Asia/Jakarta
APP_URL=https://api.familyfinance.id

APP_LOCALE=id
APP_FALLBACK_LOCALE=id
DEFAULT_CURRENCY=IDR

BCRYPT_ROUNDS=12

LOG_CHANNEL=daily
LOG_LEVEL=warning

DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=family_finance_prod
DB_USERNAME=ff_prod_user
DB_PASSWORD=<STRONG_RANDOM_DB_PASSWORD>

FILESYSTEM_DISK=private
QUEUE_CONNECTION=database
CACHE_STORE=database
SESSION_DRIVER=database
```

### 1.3 Langkah Deployment & Optimasi Produksi
```bash
cd /var/www/family-finance/backend

# 1. Install dependencies tanpa paket dev
composer install --no-dev --optimize-autoloader --no-interaction

# 2. Pastikan permission direktori storage privat aman (tidak dapat diakses publik)
chmod -R 775 storage bootstrap/cache
chown -R www-data:www-data storage bootstrap/cache

# 3. Jalankan migrasi dan seeder sistem secara aman
php artisan migrate --force
php artisan db:seed --class=Database\\Seeders\\FamilyRolePermissionSeeder --force
php artisan db:seed --class=Database\\Seeders\\DefaultCategorySeeder --force

# 4. Cache konfigurasi, route, dan event untuk performa maksimal
php artisan config:cache
php artisan route:cache
php artisan event:cache
php artisan queue:restart
```

---

## 2. Strategi Backup & Pemulihan Buku Besar (Database Backup & Recovery)

Karena **Family Finance** menyimpan buku besar keuangan (`wallet_entries` & `transactions`), strategi backup berikut wajib dijalankan di lingkungan produksi:

1. **Daily Automated Snapshot + Point-in-Time Recovery (PITR)**:
   - Aktifkan `binlog` MySQL 8.0 (`log_bin = ON`, `binlog_format = ROW`).
   - Jalankan *cron job* harian setiap pukul `01:00 WIB` menggunakan `mysqldump --single-transaction --routines --triggers`:
     ```bash
     mysqldump --single-transaction --quick --lock-tables=false \
       -u ff_backup_user -p"$DB_PASS" family_finance_prod \
       | gzip > /var/backups/family-finance/db-$(date +%F-%H%M).sql.gz
     ```
2. **Backup Penyimpanan Lampiran Privat (`storage/app/private`)**:
   - Sinkronkan direktori `storage/app/private/families/` ke penyimpanan objek terenkripsi (S3-compatible bucket dengan *Server-Side Encryption* SSE-S3 / AES-256).
3. **Verifikasi Rekonsiliasi Setelah Restore**:
   - Setelah pemulihan (*restore*), jalankan verifikasi rekonsiliasi saldo rekening (`LedgerService::reconcileWallet`) untuk memastikan `wallets.cached_balance` sama persis dengan `initial_balance + SUM(credit) - SUM(debit)` pada `wallet_entries`.

---

## 3. Persiapan Rilis Aplikasi Mobile Flutter (`mobile/`) — Android & iOS

### 3.1 Konfigurasi Endpoint API Produksi (`--dart-define`)
Aplikasi Flutter membaca URL backend melalui `String.fromEnvironment('API_BASE_URL')` di dalam [`lib/core/network/api_client.dart`](../mobile/lib/core/network/api_client.dart) sehingga **tidak ada URL produksi yang di-hardcode** di dalam source code.

### 3.2 Build Release Android (Google Play Store — `.aab` / `.apk`)
1. Siapkan *keystore* penandatanganan rilis (`upload-keystore.jks`) dan file `mobile/android/key.properties` (jangan pernah di-*commit* ke Git).
2. Jalankan pemeriksaan pra-rilis:
   ```bash
   cd mobile
   flutter analyze
   flutter test
   ```
3. Bangun Android App Bundle (`.aab`) dengan obfuscation kode Dart:
   ```bash
   flutter build appbundle --release \
     --obfuscate \
     --split-debug-info=build/app/outputs/symbols \
     --dart-define=API_BASE_URL=https://api.familyfinance.id/api/v1
   ```

### 3.3 Build Release iOS (Apple App Store — `.ipa`)
1. Pada macOS dengan Xcode, pastikan *Bundle Identifier* (`id.familyfinance.mobile`), *Provisioning Profile*, serta deskripsi `NSFaceIDUsageDescription` (untuk `local_auth`) dan `NSPhotoLibraryUsageDescription` / `NSCameraUsageDescription` (untuk `image_picker` bukti transaksi) telah terdaftar di `ios/Runner/Info.plist`.
2. Bangun arsip `.ipa`:
   ```bash
   flutter build ipa --release \
     --obfuscate \
     --split-debug-info=build/ios/symbols \
     --dart-define=API_BASE_URL=https://api.familyfinance.id/api/v1
   ```

---

## 4. Laporan Audit Bug, Risiko, & Kesiapan Rilis (Phase 13 & 14 QA Report)

### 4.1 Temuan & Perbaikan Selama Pengembangan (Resolved Issues Log)
| ID | Fase | Deskripsi Temuan | Penyelesaian | Status |
| :---: | :---: | :--- | :--- | :---: |
| `BUG-01` | Phase 3 | Kunci JSON bertitik (`transaction.view_private`) pada `assertJsonPath` diinterpretasikan sebagai objek bersarang oleh Laravel JSON Path parser. | Menggunakan pemeriksaan array langsung pada pengujian `custom_permissions`. | **FIXED** |
| `BUG-02` | Phase 8 | Konflik versi antara `drift_dev ^2.31` dan pin `test_api 0.7.6` pada Flutter SDK 3.35.3 (`flutter_test`). | Mengimplementasikan `AppDatabase extends GeneratedDatabase` secara langsung di atas `drift` & `drift_flutter` sehingga bebas konflik dependency dan tetap 100% menggunakan mesin SQLite Drift asli. | **FIXED** |
| `BUG-03` | Phase 13 | Potensi injeksi tag HTML/script pada input teks bebas (nama tagihan, deskripsi transaksi, catatan). | Menambahkan middleware global `SecurityHeadersAndSanitization` yang men-*strip* tag HTML pada seluruh input non-password dan menyuntikkan header `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `X-XSS-Protection`, dan `Referrer-Policy`. | **FIXED** |

### 4.2 Matriks Verifikasi 10 Skenario Kritis Wajib Lulus

| No | Skenario Kritis | File Pengujian Otomatis | Status |
| :---: | :--- | :--- | :---: |
| 1 | User A tidak dapat mengakses data Keluarga B | `AuthAndFamilyManagementTest`, `WalletAndCategoryTest`, `TransactionAndLedgerTest` | **PASSED** |
| 2 | `Viewer` tidak dapat membuat/mengubah transaksi atau anggaran | `TransactionAndLedgerTest`, `BudgetManagementTest` | **PASSED** |
| 3 | Transaksi `private` tidak bocor ke anggota lain di daftar, laporan, atau sync | `TransactionAndLedgerTest`, `DashboardAndReportTest`, `OfflineSynchronizationTest` | **PASSED** |
| 4 | Transaksi `transfer` tidak menambah pemasukan keluarga | `DashboardAndReportTest` | **PASSED** |
| 5 | Transaksi `transfer` (dan setoran tabungan internal) tidak menambah pengeluaran / anggaran keluarga | `DashboardAndReportTest`, `BudgetManagementTest`, `PlanningModulesAndHardeningTest` | **PASSED** |
| 6 | Request sinkronisasi / transaksi duplikat tidak menggandakan transaksi atau mutasi saldo | `TransactionAndLedgerTest`, `OfflineSynchronizationTest` | **PASSED** |
| 7 | Transaksi offline langsung tersimpan di SQLite dan bertahan saat restart | `mobile/test/widget_test.dart` (`PHASE 11`) | **PASSED** |
| 8 | Penghapusan record tersinkronisasi melalui *tombstone* (`action = 'delete'`) | `OfflineSynchronizationTest`, `mobile/test/widget_test.dart` | **PASSED** |
| 9 | Sinkronisasi gagal dijadwalkan *retry* dengan *exponential backoff* | `mobile/test/widget_test.dart` (`PHASE 11`) | **PASSED** |
| 10 | Konflik revisi keuangan dideteksi secara eksplisit dan tidak pernah ditimpa diam-diam | `OfflineSynchronizationTest`, `mobile/test/widget_test.dart` | **PASSED** |
