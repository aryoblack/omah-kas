# Panduan Pengembangan & Setup — Family Finance

## 1. Prasyarat Lingkungan (Toolchain)

Hasil pemeriksaan lingkungan kerja saat ini:
- **OS**: Windows (Laragon Environment)
- **PHP**: `8.3.29` (dengan ekstensi `bcmath`, `pdo_mysql`, `intl`, `mbstring`, `openssl`, `gd`, `zip`)
- **Composer**: `2.2.32`
- **MySQL**: `8.0.30`
- **Flutter**: `3.35.3` (Channel Stable)
- **Dart**: `3.9.2`
- **Git**: `2.45.1`

---

## 2. Struktur Monorepo

Proyek ini dikelola dalam satu repositori Git dengan pemisahan bersih antara backend dan mobile:

```text
e:\laragon\www\family-finance\
├── backend/          # Laravel 13 API Server
├── mobile/           # Flutter Mobile App
├── docs/             # Dokumentasi Teknis & Arsitektur
└── README.md
```

---

## 3. Setup Backend Laravel (`backend/`)

### 3.1 Instalasi & Konfigurasi
1. Masuk ke direktori backend:
   ```powershell
   cd e:\laragon\www\family-finance\backend
   ```
2. Salin konfigurasi `.env.example` ke `.env`:
   ```powershell
   Copy-Item .env.example .env
   ```
3. Konfigurasi koneksi database MySQL 8 dan lokalisasi pada `.env`:
   ```dotenv
   APP_NAME="Family Finance API"
   APP_ENV=local
   APP_DEBUG=true
   APP_TIMEZONE=Asia/Jakarta
   APP_URL=http://localhost:8000
   APP_LOCALE=id
   APP_FALLBACK_LOCALE=id

   DB_CONNECTION=mysql
   DB_HOST=127.0.0.1
   DB_PORT=3306
   DB_DATABASE=family_finance
   DB_USERNAME=root
   DB_PASSWORD=

   FILESYSTEM_DISK=private
   ```
4. Buat database di MySQL:
   ```powershell
   mysql -u root -e "CREATE DATABASE IF NOT EXISTS family_finance CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
   mysql -u root -e "CREATE DATABASE IF NOT EXISTS family_finance_test CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
   ```
5. Jalankan migrasi dan seeder kategori awal:
   ```powershell
   php artisan key:generate
   php artisan migrate --seed
   ```
6. Jalankan server pengembangan:
   ```powershell
   php artisan serve --host=0.0.0.0 --port=8000
   ```

---

## 4. Setup Aplikasi Mobile Flutter (`mobile/`)

### 4.1 Instalasi Dependensi & Code Generation
1. Masuk ke direktori mobile:
   ```powershell
   cd e:\laragon\www\family-finance\mobile
   ```
2. Unduh paket Flutter:
   ```powershell
   flutter pub get
   ```
3. Jalankan *code generator* untuk **Drift**, **Freezed**, dan **JsonSerializable**:
   ```powershell
   dart run build_runner build --delete-conflicting-outputs
   ```
4. Jalankan analisis statis dan pengujian:
   ```powershell
   flutter analyze
   flutter test
   ```

---

## 5. Standar Kualitas Kode

1. **Laravel / PHP**:
   - Gunakan `declare(strict_types=1);` di seluruh file PHP baru.
   - Gunakan *type hints* eksplisit pada parameter dan nilai kembalian fungsi.
   - Semua perhitungan uang wajib melalui `FinancialMathService` (`bcmath`).
   - Format kode dengan **Laravel Pint** (`./vendor/bin/pint`).
2. **Flutter / Dart**:
   - Semua model domain wajib *immutable* (`@freezed`).
   - Widget tidak boleh melakukan perhitungan bisnis atau memanggil Dio/Drift secara langsung; semua melalui Riverpod Notifier -> Repository.
   - Semua teks antarmuka pengguna wajib dalam **Bahasa Indonesia** dengan format Rupiah (`Rp 1.500.000`).
