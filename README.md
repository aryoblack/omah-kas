# Family Finance

**Family Finance** adalah aplikasi pencatat dan pengelola keuangan keluarga *production-grade* berbasis **Flutter (Android & iOS)** dengan backend **Laravel REST API (`/api/v1`)**, buku besar mutasi rekening yang *immutable* (**Financial Ledger / `wallet_entries`**), dan arsitektur **Offline-First Hybrid Cloud Synchronization**.

---

## 1. Fitur Utama

- **Pencatatan Transaksi & Transfer Atomik**: Mencatat pemasukan (`income`), pengeluaran (`expense`), dan transfer antar-rekening (`transfer`) dengan cepat dan aman.
- **Immutable Financial Ledger (`wallet_entries`)**: Setiap perubahan saldo rekening didasarkan pada buku besar kredit/debit (`Saldo = Initial Balance + Total Credit - Total Debit`) dengan mekanisme *reversal entry* untuk koreksi/penghapusan dan fitur rekonsiliasi saldo.
- **Multi-Keluarga & Hak Akses Granular (RBAC)**: Mendukung peran `Owner`, `Admin`, `Member`, dan `Viewer` yang dapat dikembangkan melalui `family_roles` dan `family_permissions`, kode undangan dengan masa berlaku, serta perpindahan keluarga aktif (*family switching*).
- **Keuangan Bersama & Pribadi (`Shared` & `Private` Finance)**: Memisahkan visibilitas transaksi bersama keluarga dan transaksi pribadi anggota secara ketat hingga ke tingkat laporan dan sinkronisasi.
- **Perencanaan Keuangan Lengkap**: Anggaran bulanan (`budgets`), Target Tabungan (`savings_goals` & `savings_entries`), Utang & Piutang (`debts` & `debt_payments`), Tagihan (`bills`), serta Transaksi Berulang (`recurring_transactions`).
- **Dashboard & Laporan Eksekutif**: Grafik arus kas (*cashflow chart*), komposisi kategori pengeluaran, serta ekspor laporan ke **PDF** dan **Excel**.
- **Offline-First & Sinkronisasi Cerdas**: Tetap berfungsi penuh tanpa internet menggunakan **Drift (SQLite)** dengan *sync queue*, *idempotency check*, *monotonic server cursor*, *bootstrap resync*, dan penanganan konflik eksplisit.

---

## 2. Struktur Workspace

```text
family-finance/
│
├── backend/                      # Proyek Laravel REST API (/api/v1) [Dibangun mulai Phase 2]
│
├── mobile/                       # Proyek Flutter Android & iOS [Dibangun mulai Phase 8]
│
├── docs/                         # Dokumentasi Arsitektur & Spesifikasi Sistem
│   ├── SRS.md                    # Software Requirements Specification
│   ├── ERD.md                    # Entity-Relationship Diagram (Mermaid)
│   ├── DATABASE.md               # Spesifikasi 27 Tabel Database & Indeks
│   ├── API_SPECIFICATION.md      # Kontrak Lengkap REST API /api/v1
│   ├── ARCHITECTURE.md           # Clean Architecture, Modular Monolith, & Design System
│   ├── SYNC_DESIGN.md            # Desain Offline-First & Resolusi Konflik
│   ├── DEVELOPMENT_ROADMAP.md    # Peta Jalan 14 Fase Pengembangan
│   ├── SECURITY.md               # Spesifikasi Keamanan & Otorisasi
│   ├── DEVELOPMENT_GUIDE.md      # Panduan Konfigurasi & Standar Kode
│   └── TESTING.md                # Strategi Pengujian & Skenario Kritis
│
├── README.md                     # Dokumentasi Utama Proyek
└── CHANGELOG.md                  # Catatan Perubahan per Fase
```

---

## 3. Lingkungan & Teknologi

| Lapisan | Teknologi & Standar |
| :--- | :--- |
| **Backend API** | PHP 8.3+, Laravel REST API (`/api/v1`), Laravel Sanctum, BCMath Precision |
| **Server Database** | MySQL 8.0 (`BIGINT` PK, `UUID`, `DECIMAL(18,2)`, ISO 4217 Currency, `ON DELETE RESTRICT`) |
| **Mobile App** | Flutter 3.35+, Dart 3.9+, Riverpod, GoRouter, Dio, Drift (SQLite), Freezed |
| **Keamanan Mobile** | `flutter_secure_storage`, `local_auth` (Biometrik & PIN) |
| **Visualisasi & UI** | `fl_chart`, Tema Fintech Modern (`#16A34A` Primary, `#0D9488` Secondary, Font `Inter`, Light & Dark Mode) |

---

## 4. Indeks Dokumentasi

1. [Software Requirements Specification (SRS.md)](docs/SRS.md)
2. [Entity-Relationship Diagram (ERD.md)](docs/ERD.md)
3. [Database Specification (DATABASE.md)](docs/DATABASE.md)
4. [REST API v1 Specification (API_SPECIFICATION.md)](docs/API_SPECIFICATION.md)
5. [System Architecture & UI Design System (ARCHITECTURE.md)](docs/ARCHITECTURE.md)
6. [Offline-First Synchronization Design (SYNC_DESIGN.md)](docs/SYNC_DESIGN.md)
7. [14-Phase Development Roadmap (DEVELOPMENT_ROADMAP.md)](docs/DEVELOPMENT_ROADMAP.md)
8. [Security Architecture (SECURITY.md)](docs/SECURITY.md)
9. [Development & Setup Guide (DEVELOPMENT_GUIDE.md)](docs/DEVELOPMENT_GUIDE.md)
10. [Testing Strategy (TESTING.md)](docs/TESTING.md)
11. [Changelog (CHANGELOG.md)](CHANGELOG.md)
