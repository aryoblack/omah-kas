# Peta Jalan Pengembangan (Roadmap & Implementation Checklist) — Family Finance

Dokumen ini melacak progres pembangunan **Family Finance** secara bertahap dan terukur sesuai dengan 8 fase rekayasa perangkat lunak.

---

## PHASE 0 — REPOSITORY ANALYSIS (SELESAI)
- [x] Inspeksi direktori kerja (`e:\laragon\www\family-finance`).
- [x] Identifikasi aplikasi yang sudah ada (direktori masih kosong/bersih).
- [x] Inspeksi versi toolchain (PHP 8.3.29, Composer 2.2.32, MySQL 8.0.30, Flutter 3.35.3, Dart 3.9.2, Git 2.45.1).
- [x] Verifikasi ekstensi PHP kritis (`bcmath`, `pdo_mysql`, `intl`, `mbstring`, `openssl`).
- [x] Rancang struktur repositori monorepo (`backend/`, `mobile/`, `docs/`).
- [x] Identifikasi risiko teknis utama (konsistensi buku besar, atomisitas transfer, isolasi privasi laporan, dan sinkronisasi offline-first).
- [x] Buat paket dokumentasi awal lengkap di `docs/` dan `README.md`.

---

## PHASE 1 — PROJECT FOUNDATION
- [ ] Inisialisasi repositori Git dan `.gitignore` tingkat root.
- [ ] Inisialisasi proyek Laravel 13 di dalam `backend/`.
- [ ] Konfigurasi `.env` dan `.env.example` (MySQL `family_finance`, Timezone `Asia/Jakarta`, Locale `id`, Currency `IDR`).
- [ ] Inisialisasi proyek Flutter di dalam `mobile/` dengan struktur *feature-first*.
- [ ] Instalasi dan verifikasi kompatibilitas paket inti Flutter (`flutter_riverpod`, `go_router`, `dio`, `drift`, `drift_flutter`, `freezed`, `json_serializable`, `flutter_secure_storage`, `local_auth`, `connectivity_plus`, `workmanager`, `fl_chart`, `image_picker`, `intl`, `uuid`).
- [ ] Konfigurasi alat kualitas kode (Laravel Pint, PHPUnit, Flutter Lints).

---

## PHASE 2 — BACKEND FOUNDATION
- [ ] Buat seluruh migrasi database (22 tabel termasuk `sync_devices` dan `sync_changes` dengan indeks, FK, `DECIMAL(18,2)`, dan `UUID`).
- [ ] Buat Eloquent Models, Enums, Relationships, dan Scopes.
- [ ] Buat `CategorySeeder` untuk kategori pemasukan & pengeluaran default Bahasa Indonesia.
- [ ] Implementasikan `FinancialMathService` berbasis `bcmath` dan `WalletLedgerService`.
- [ ] Implementasikan modul Authentication (`/api/v1/auth/*`) dengan Sanctum & manajemen `user_devices`.
- [ ] Implementasikan modul Family, Family Members, Roles, Granular Permissions, dan Policies.
- [ ] Implementasikan modul Wallets, Categories, Transactions (`income`, `expense`, `transfer` atomik), dan Transaction Attachments (private storage).
- [ ] Tulis dan jalankan Feature & Unit Tests untuk Fase 2.

---

## PHASE 3 — FLUTTER FOUNDATION
- [ ] Implementasikan Design System & Theme (`#16A34A` Primary, `#0D9488` Secondary, tipografi Inter, tema Terang & Gelap).
- [ ] Bangun seluruh komponen UI reusable (`BalanceCard`, `IncomeExpenseCard`, `TransactionTile`, `WalletCard`, `BudgetProgressCard`, `CategoryIcon`, `FamilyMemberAvatar`, `SyncStatusIndicator`, `EmptyState`, `ErrorState`, `LoadingState`).
- [ ] Implementasikan skema database lokal **Drift (SQLite)** beserta DAO dan tabel `sync_outbox`, `sync_metadata`, `sync_conflicts`.
- [ ] Implementasikan Dio API Client dengan interceptor Sanctum token (`flutter_secure_storage`) dan penanganan error terstruktur.
- [ ] Implementasikan GoRouter dan Bottom Navigation 5 tab (`Home`, `Transaksi`, `Tambah`, `Laporan`, `Keluarga`).
- [ ] Implementasikan layar Otentikasi (Login, Registrasi, Kunci Biometrik/PIN) dan Dashboard Utama.
- [ ] Tulis dan jalankan Unit, Database, dan Widget Tests untuk Fase 3.

---

## PHASE 4 — FINANCIAL MODULES (BACKEND & FLUTTER)
- [ ] Implementasikan modul Anggaran Bulanan (`budgets`, `budget_details`) dan perhitungan realisasi khusus pengeluaran valid.
- [ ] Implementasikan modul Target Tabungan (`savings_goals`, `savings_transactions`) beserta penautan mutasi dompet.
- [ ] Implementasikan modul Utang & Piutang (`debts`, `debt_payments`) dengan perlindungan kelebihan bayar (*overpayment protection*).
- [ ] Implementasikan modul Tagihan (`bills`), Transaksi Berulang (`recurring_transactions`), dan Kalender Keuangan.
- [ ] Implementasikan endpoint dan layar Dashboard & Laporan (`/dashboard`, `/reports/summary`, `/reports/cashflow`, `/reports/categories`) dengan grafik `fl_chart`.
- [ ] Tulis dan jalankan pengujian otomatis untuk seluruh modul keuangan Fase 4.

---

## PHASE 5 — FAMILY MODULES (BACKEND & FLUTTER)
- [ ] Implementasikan sistem Undangan Keluarga (`family_invitations` dengan `token_hash` aman).
- [ ] Implementasikan manajemen anggota keluarga, perubahan peran (`owner`, `admin`, `member`, `viewer`), dan pengaturan matriks 8 izin granular.
- [ ] Pastikan penegakan transaksi `shared` vs `private` di seluruh lapisan API, laporan, dan UI Flutter.
- [ ] Implementasikan pusat Notifikasi dan Activity Logs.
- [ ] Tulis dan jalankan pengujian isolasi keluarga, peran, dan privasi untuk Fase 5.

---

## PHASE 6 — OFFLINE SYNC ENGINE
- [ ] Implementasikan endpoint backend `/api/v1/sync/register-device`, `/api/v1/sync/push`, `/api/v1/sync/pull`, dan `/api/v1/sync/status`.
- [ ] Implementasikan `SyncEngine` di Flutter: pemrosesan antrean `sync_outbox`, pull berbasis cursor monotonik server, *exponential backoff retry*, dan pemulihan saat aplikasi dimulai ulang (*restart recovery*).
- [ ] Implementasikan deteksi konflik versi (`base_version` vs `server_version`) dan antarmuka pengguna **Resolusi Konflik** di Flutter.
- [ ] Integrasikan sinkronisasi latar belakang (`workmanager`) dan sinkronisasi latar depan (*foreground connectivity listener* & *pull-to-refresh*).
- [ ] Tulis dan jalankan pengujian idempotensi, tombstones, ketahanan restart, dan resolusi konflik multi-perangkat.

---

## PHASE 7 — HARDENING & PRODUCTION READINESS
- [ ] Audit keamanan menyeluruh (rate limiting, validasi unggahan file privat, sanitasi log, pencegahan kebocoran data agregat).
- [ ] Jalankan seluruh rangkaian pengujian otomatis (10 skenario kritis wajib lulus 100%).
- [ ] Optimasi performa query database dan indeks MySQL / SQLite.
- [ ] Penyempurnaan dokumentasi akhir, koleksi pengujian API, dan panduan deployment produksi.
