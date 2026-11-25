# Catatan Deployment & Operasional — Family Finance (`finance.aryocoding.com`)

Panduan ringkas untuk deploy, update, dan troubleshooting aplikasi **Family Finance** (Laravel 13 API + Flutter Web + Android APK Auto-Update) pada hosting cPanel (`~/public_html/finance.aryocoding.com`).

---

## 1. Struktur Direktori & URL Production

- **Document Root**: `~/public_html/finance.aryocoding.com/`
- **Aplikasi Web (Flutter)**: `https://finance.aryocoding.com/`
- **REST API (Laravel v1)**: `https://finance.aryocoding.com/api/v1/` (di-rewrite oleh `.htaccess` ke `backend/public/index.php`)
- **Download APK Android**: `https://finance.aryocoding.com/downloads/family-finance-latest.apk`
- **Health Check**: `https://finance.aryocoding.com/api/v1/health`
- **Version Control Android**: `https://finance.aryocoding.com/api/v1/app-version`

Aturan di `mobile/web/.htaccess` (ikut ter-copy ke `deploy/web/.htaccess`):
- Mengarahkan `/api/*` dan `/sanctum/*` ke `backend/public/index.php` serta meneruskan header `Authorization`.
- Mengarahkan `/storage/*` ke `backend/public/storage/*`.
- Memblokir akses web langsung ke file sensitif `backend/` (`.env`, `app/`, `config/`, `database/`, `storage/`, `vendor/`, dll.) dengan status `403 Forbidden`.

---

## 2. Setup Awal di Hosting (SSH cPanel)

### A. Setup Backend Laravel (`backend/`)
```bash
cd ~/public_html/finance.aryocoding.com
git clone --depth 1 https://github.com/aryoblack/family-finance.git temp-repo
mv temp-repo/backend ./backend
rm -rf temp-repo

cd ~/public_html/finance.aryocoding.com/backend
composer install --no-dev --optimize-autoloader
cp .env.example .env
php artisan key:generate
```

### B. Konfigurasi `.env` Production (`backend/.env`)
```env
APP_NAME="Family Finance API"
APP_ENV=production
APP_DEBUG=false
APP_TIMEZONE=Asia/Jakarta
APP_URL=https://finance.aryocoding.com

DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=apparyoc_family_finance
DB_USERNAME=apparyoc_family_finance
DB_PASSWORD="PASSWORD_DATABASE_ANDA"

APP_ANDROID_LATEST_VERSION=1.0.0
APP_ANDROID_LATEST_BUILD=1
APP_ANDROID_MIN_BUILD=1
APP_ANDROID_APK_URL=https://finance.aryocoding.com/downloads/family-finance-latest.apk
APP_ANDROID_RELEASE_NOTES="Rilis Family Finance v1.0.0 dengan sinkronisasi offline-first & manajemen keuangan keluarga."
```

> **Catatan MySQL Error `1044` (Access denied)**:
> Di cPanel → **Manage My Databases** → **Add User To Database**, pastikan user MySQL sudah dihubungkan ke database terkait dengan mencentang **ALL PRIVILEGES**.

### C. Migrasi, Seeder, Storage, dan Cache
```bash
cd ~/public_html/finance.aryocoding.com/backend
php artisan config:clear
php artisan migrate --force
php artisan db:seed --force
php artisan storage:link
php artisan config:cache
php artisan route:cache
```

### D. Deploy Flutter Web & APK via Git
```bash
cd ~/public_html/finance.aryocoding.com
git clone --depth 1 https://github.com/aryoblack/family-finance.git temp-deploy
cp -a temp-deploy/deploy/web/. ./
mkdir -p downloads
cp temp-deploy/deploy/downloads/family-finance-latest.apk ./downloads/
rm -rf temp-deploy
```

---

## 3. Auto-Deploy ke Hosting via GitHub Actions (SSH)

Setiap kali `git push origin main`, workflow [`.github/workflows/deploy.yml`](../.github/workflows/deploy.yml) akan otomatis melakukan sinkronisasi ke hosting cPanel (`finance.aryocoding.com`):
- `deploy/web/` → `~/public_html/finance.aryocoding.com/` (tanpa menghapus `backend/`, `downloads/`, `.well-known/`)
- `deploy/downloads/` → `~/public_html/finance.aryocoding.com/downloads/`
- `deploy/app-version.json` → `~/public_html/finance.aryocoding.com/app-version.json` (dan otomatis menyinkronkan `APP_ANDROID_LATEST_VERSION`, `APP_ANDROID_LATEST_BUILD`, `APP_ANDROID_MIN_BUILD`, `APP_ANDROID_APK_URL`, serta `APP_ANDROID_RELEASE_NOTES` ke `backend/.env` server)
- `backend/` → `~/public_html/finance.aryocoding.com/backend/` (tanpa menimpa `.env`, `storage/`, `vendor/`, dan symlink `public/storage`), lalu menjalankan `composer install --no-dev`, `php artisan migrate --force`, `config:cache`, dan `route:cache`.

### Setup GitHub Secrets (Sekali Saja)
Di repository GitHub → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**, tambahkan:

| Nama Secret | Wajib | Keterangan / Contoh |
| :--- | :---: | :--- |
| `SSH_HOST` | Ya | Hostname atau IP server cPanel (mis. `finance.aryocoding.com` atau IP server) |
| `SSH_USER` | Ya | Username SSH / cPanel (mis. `apparyoc`) |
| `SSH_PRIVATE_KEY` | Ya | Isi private key SSH (format OpenSSH, dari `-----BEGIN ... PRIVATE KEY-----` sampai `END`) yang public key-nya sudah di-authorize di cPanel |
| `SSH_PORT` | Opsional | Port SSH jika bukan `22` (mis. `2222` atau `7822`) |
| `DEPLOY_PATH` | Opsional | Path tujuan di server (default: `~/public_html/finance.aryocoding.com`) |

---

## 4. Cara Rilis Update (Web & Android Auto-Update)

### Langkah di Komputer Lokal
1. **Naikkan versi aplikasi** di `mobile/pubspec.yaml`, contoh:
   ```yaml
   version: 1.0.1+2
   ```
   (`1.0.1` = `versionName`, `2` = `buildNumber`).

2. **Build ulang Flutter Web & APK Release**:
   ```powershell
   cd e:\laragon\www\family-finance\mobile
   flutter build web --release --dart-define=API_BASE_URL=https://finance.aryocoding.com/api/v1/
   flutter build apk --release --dart-define=API_BASE_URL=https://finance.aryocoding.com/api/v1/
   ```

3. **Salin hasil build ke folder `deploy/` lalu push ke GitHub**:
   ```powershell
   $root = "e:\laragon\www\family-finance"
   Remove-Item "$root\deploy\web\*" -Recurse -Force
   Copy-Item "$root\mobile\build\web\*" "$root\deploy\web\" -Recurse -Force
   Copy-Item "$root\mobile\build\app\outputs\flutter-apk\app-release.apk" "$root\deploy\downloads\family-finance-latest.apk" -Force

   cd $root
   git add -A
   git commit -m "chore(release): bump app to v1.0.1+2"
   git push origin main
   ```

### Langkah di Server Hosting (SSH)
1. **Tarik update kode & bundle `deploy/`**:
   ```bash
   cd ~/public_html/finance.aryocoding.com
   git clone --depth 1 https://github.com/aryoblack/family-finance.git temp-deploy
   cp -a temp-deploy/deploy/web/. ./
   cp temp-deploy/deploy/downloads/family-finance-latest.apk ./downloads/
   # Jika ada update backend juga, sinkronkan folder backend/ lalu jalankan composer & migrate
   rm -rf temp-deploy
   ```

2. **Update versi di `backend/.env`** lalu refresh config cache:
   ```env
   APP_ANDROID_LATEST_VERSION=1.0.1
   APP_ANDROID_LATEST_BUILD=2
   APP_ANDROID_MIN_BUILD=1
   APP_ANDROID_RELEASE_NOTES="Perbaikan bug dan peningkatan performa."
   ```
   ```bash
   cd ~/public_html/finance.aryocoding.com/backend
   php artisan config:cache
   ```
   Aplikasi Android yang terpasang pada perangkat pengguna (`buildNumber < APP_ANDROID_LATEST_BUILD`) akan otomatis memunculkan dialog update saat membuka Dashboard.

---

## 4. Pengujian & Catatan Lokal (Windows / Laragon)

- **Backend Lokal**: Gunakan Laragon Apache (`http://127.0.0.1:81/family-finance/backend/public/api/v1/`) karena `php artisan serve` di Windows bersifat *single-threaded* dan mudah memicu timeout pada request paralel dari browser.
- **Flutter Web Lokal**: Pastikan `sqlite3.wasm` dan `drift_worker.js` berada di `mobile/web/`. Jalankan dengan:
  ```powershell
  cd e:\laragon\www\family-finance\mobile
  flutter run -d chrome --web-port=57208
  ```
- **Akun Demo Lokal**: `demo@familyfinance.id` / `Password123!`.
- **Verifikasi Test**:
  - Backend: `cd backend && php artisan test`
  - Mobile: `cd mobile && flutter analyze && flutter test`
