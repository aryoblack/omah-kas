# Spesifikasi REST API v1 — Family Finance

## 1. Standar Kontrak API

- **Base URL Prefix**: `/api/v1`
- **Format Pertukaran Data**: `application/json`
- **Headers Standar**:
  - `Accept: application/json`
  - `Content-Type: application/json`
  - `Authorization: Bearer <sanctum_token>` (wajib pada seluruh endpoint terproteksi)
  - `X-Family-ID: <family_uuid_or_id>` (menentukan konteks keluarga aktif untuk endpoint yang bersifat *family-scoped* seperti `/wallets`, `/transactions`, `/dashboard`, `/budgets`, `/reports`, `/sync/*`)
  - `X-Device-ID: <device_uuid>` (mengidentifikasi perangkat untuk audit dan sinkronisasi)
  - `X-Idempotency-Key: <uuid>` (didukung pada seluruh mutasi `POST`/`PUT` dan wajib pada transaksi keuangan serta `/sync/push`)

> **Kompatibilitas Rute Keluarga**: Selain pengiriman konteks keluarga melalui header `X-Family-ID` atau `default_family_id` pengguna yang terverifikasi keanggotaannya di server, API juga mendukung parameter `family_id` pada query/route agar tetap *backward-compatible* dan mudah digunakan di berbagai skenario integrasi. Server **selalu** memverifikasi keanggotaan pengguna pada keluarga tersebut melalui tabel `family_members`.

### 1.1 Struktur JSON Response Konsisten
```json
{
  "success": true,
  "message": "Data berhasil dimuat.",
  "data": {},
  "meta": {
    "current_page": 1,
    "per_page": 20,
    "total": 100,
    "server_cursor": 1520,
    "timestamp": "2026-11-22T05:51:51+07:00"
  }
}
```

---

## 2. Daftar Endpoint Lengkap (`/api/v1`)

### 2.1 Authentication (`/api/v1/auth`)
| Method | Endpoint | Deskripsi |
| :--- | :--- | :--- |
| `POST` | `/api/v1/auth/register` | Registrasi pengguna baru (opsional sekaligus membuat keluarga awal), pendaftaran perangkat awal (`devices`), pembuatan token Sanctum. |
| `POST` | `/api/v1/auth/login` | Otentikasi email & password, registrasi/update perangkat (`devices`), pengembalian token Sanctum. |
| `POST` | `/api/v1/auth/logout` | Mencabut token Sanctum untuk perangkat saat ini. |
| `POST` | `/api/v1/auth/logout-all` | Mencabut seluruh token Sanctum pengguna di semua perangkat. |
| `GET` | `/api/v1/auth/me` | Mengambil profil pengguna aktif, keluarga aktif, serta daftar keanggotaan keluarga dan izinnya. |
| `PUT` | `/api/v1/auth/profile` | Memperbarui profil pengguna (`name`, `phone`, `locale`, `timezone`) serta mengganti password (`current_password` + `password`). |
| `POST` | `/api/v1/auth/forgot-password` | Meminta token pengaturan ulang kata sandi (*password reset*). |
| `POST` | `/api/v1/auth/reset-password` | Mengatur ulang kata sandi menggunakan token reset dan mencabut seluruh sesi token lama. |

### 2.2 Family, Members, & Invitations (`/api/v1/families` & `/api/v1/invitations`)
| Method | Endpoint | Deskripsi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/families` | Mengambil daftar seluruh keluarga yang diikuti pengguna. |
| `POST` | `/api/v1/families` | Membuat keluarga baru (mata uang ISO 4217, timezone, menetapkan pembuat sebagai `Owner`, men-*seed* peran dan kategori default). |
| `GET` | `/api/v1/families/{id}` | Mengambil detail keluarga beserta daftar peran dan ringkasan anggota. |
| `PUT` | `/api/v1/families/{id}` | Memperbarui profil, mata uang, atau zona waktu keluarga. |
| `POST` | `/api/v1/families/{id}/switch` | Mengatur keluarga aktif default (`default_family_id`) untuk sesi pengguna. |
| `GET` | `/api/v1/families/{id}/roles` | Mengambil daftar peran (`owner`, `admin`, `member`, `viewer`) beserta matriks `permissions`. |
| `POST` | `/api/v1/families/{id}/invitations` | Membuat undangan anggota baru dengan peran tertentu dan tanggal kedaluwarsa (*expiration*). |
| `GET` | `/api/v1/families/{id}/members` | Mengambil daftar anggota keluarga beserta peran dan izinnya. |
| `PUT` | `/api/v1/families/{id}/members/{memberId}` | Mengubah peran (`Owner`, `Admin`, `Member`, `Viewer`) atau *custom permissions* anggota keluarga. |
| `DELETE` | `/api/v1/families/{id}/members/{memberId}` | Mengeluarkan anggota dari keluarga (*member removal*). |
| `POST` | `/api/v1/invitations/accept` | Menerima undangan masuk ke keluarga menggunakan `invitation_code`. |

### 2.3 Dashboard (`/api/v1/dashboard`)
| Method | Endpoint | Deskripsi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/dashboard` | Ringkasan total saldo keluarga, pemasukan bulan ini, pengeluaran bulan ini, sisa anggaran, transaksi terbaru, dan progres tabungan. |
| `GET` | `/api/v1/dashboard/cashflow` | Data grafik arus kas (*cashflow chart*: pemasukan vs pengeluaran per periode, tanpa menyertakan transfer). |
| `GET` | `/api/v1/dashboard/categories` | Data grafik komposisi pengeluaran per kategori (*expense category chart*). |

### 2.4 Wallet & Financial Ledger (`/api/v1/wallets`)
| Method | Endpoint | Deskripsi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/wallets` | Daftar rekening/dompet keluarga terpaginasi dengan filter `type`, `visibility`, `is_archived`, `search` (mematuhi visibilitas `shared`/`private`). |
| `POST` | `/api/v1/wallets` | Membuat rekening/dompet baru dengan `initial_balance` dan `visibility` (`shared`/`private`). |
| `GET` | `/api/v1/wallets/{id}` | Mengambil detail rekening/dompet (mendukung ID numerik atau UUID). |
| `PUT` | `/api/v1/wallets/{id}` | Memperbarui metadata rekening/dompet (menolak mutasi langsung `cached_balance`, `balance`, atau perubahan `initial_balance`). |
| `DELETE` | `/api/v1/wallets/{id}` | Menghapus (*soft-delete*) rekening yang belum memiliki riwayat transaksi atau mutasi ledger. |
| `GET` | `/api/v1/wallets/{id}/balance` | Mengambil saldo terkini rekening beserta hasil verifikasi rekonsiliasi ledger (`Initial Balance + Total Credit - Total Debit`). |
| `GET` | `/api/v1/wallets/{id}/entries` | Mengambil riwayat buku besar mutasi rekening (`wallet_entries` — `credit`, `debit`, `reversal`, `balance_after`) secara terpaginasi. |
| `POST` | `/api/v1/wallets/{id}/reconcile` | Menjalankan rekonsiliasi saldo rekening (`cached_balance`) terhadap buku besar (`wallet_entries`) dengan row lock. |

### 2.5 Categories (`/api/v1/categories`)
| Method | Endpoint | Deskripsi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/categories` | Daftar kategori pemasukan dan pengeluaran keluarga terpaginasi dengan filter `type`, `is_system`, `search`. |
| `POST` | `/api/v1/categories` | Membuat kategori kustom keluarga baru (`income` atau `expense`). |
| `GET` | `/api/v1/categories/{id}` | Mengambil detail kategori keluarga. |
| `PUT` | `/api/v1/categories/{id}` | Memperbarui kategori keluarga (melindungi tipe kategori sistem). |
| `DELETE` | `/api/v1/categories/{id}` | Menghapus (*soft-delete*) kategori kustom yang tidak terkunci sistem dan belum digunakan transaksi/anggaran. |

### 2.6 Transactions (`/api/v1/transactions`)
| Method | Endpoint | Deskripsi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/transactions` | Daftar transaksi keluarga terpaginasi dengan filter tipe, rekening, kategori, rentang tanggal, pencarian, `include_trashed`, dan visibilitas (`shared`/`private`). |
| `POST` | `/api/v1/transactions` | Mencatat transaksi baru (`income`, `expense`, atau `transfer`) beserta pembuatan entri `wallet_entries` secara atomik (dilindungi `X-Idempotency-Key`). |
| `POST` | `/api/v1/transactions/transfer` | Endpoint khusus transfer antar-rekening: membuat `debit` pada rekening asal dan `credit` pada rekening tujuan secara atomik dengan `row lock` terurut. |
| `GET` | `/api/v1/transactions/{uuid}` | Mengambil detail transaksi beserta entri ledger (`wallet_entries`) dan lampiran (`transaction_attachments`). |
| `PUT` | `/api/v1/transactions/{uuid}` | Mengoreksi transaksi: membuat *reversal entry* atas `wallet_entries` lama, membuat *replacement entry* baru, dan memperbarui saldo rekening secara atomik. |
| `DELETE` | `/api/v1/transactions/{uuid}` | Menghapus transaksi (*soft-delete*): membuat *reversal entry* pada `wallet_entries`, memulihkan saldo rekening, dan mencatat *tombstone* pada `sync_operations`. |
| `POST` | `/api/v1/transactions/{uuid}/restore` | Memulihkan transaksi yang telah di-*soft-delete* dan mencatat kembali entri pengganti pada `wallet_entries` secara atomik. |
| `POST` | `/api/v1/transactions/{uuid}/attachments` | Mengunggah foto/dokumen bukti transaksi ke penyimpanan privat (`private` disk). |
| `GET` | `/api/v1/attachments/{uuid}/download` | Mengunduh lampiran transaksi setelah verifikasi otorisasi keluarga dan privasi. |

### 2.7 Budgets (`/api/v1/budgets`)
| Method | Endpoint | Deskripsi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/budgets` | Daftar anggaran keluarga terpaginasi dengan filter `period_year` & `period_month`. |
| `POST` | `/api/v1/budgets` | Membuat anggaran bulanan baru beserta rincian kategori pengeluaran (`budget_details`). |
| `POST` | `/api/v1/budgets/copy-previous` | Menyalin anggaran dan rincian kategori dari periode sebelumnya ke `target_year` & `target_month`. |
| `GET` | `/api/v1/budgets/{id}` | Mengambil detail anggaran bulanan beserta `details`. |
| `PUT` | `/api/v1/budgets/{id}` | Memperbarui anggaran bulanan dan menyelaraskan rincian kategori (`budget_details`). |
| `DELETE` | `/api/v1/budgets/{id}` | Menghapus (*soft-delete*) anggaran bulanan dan mencatat *tombstone* pada `sync_operations`. |
| `GET` | `/api/v1/budgets/{id}/progress` | Mengambil rincian realisasi anggaran per kategori, sisa anggaran, pengeluaran tak teranggarkan (*unbudgeted expenses*), dan status peringatan (`normal`, `warning`, `exceeded`). Hanya menghitung transaksi `expense` valid dan tidak pernah menghitung `transfer` maupun `income`. |

### 2.8 Savings Goals (`/api/v1/savings-goals`)
| Method | Endpoint | Deskripsi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/savings-goals` | Daftar target tabungan keluarga beserta progres pencapaian. |
| `POST` | `/api/v1/savings-goals` | Membuat target tabungan baru. |
| `POST` | `/api/v1/savings-goals/{id}/entries` | Mencatat setoran (`credit`) atau penarikan (`debit`) pada `savings_entries` dan memperbarui `current_amount` secara atomik. |

### 2.9 Debts & Receivables (`/api/v1/debts`)
| Method | Endpoint | Deskripsi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/debts` | Daftar utang (`payable`) dan piutang (`receivable`) keluarga. |
| `POST` | `/api/v1/debts` | Mencatat utang atau piutang baru. |
| `POST` | `/api/v1/debts/{id}/payments` | Mencatat pembayaran cicilan utang/piutang (`debt_payments`) dan memperbarui `remaining_amount` secara konsisten. |

### 2.10 Bills, Recurring Transactions, & Notifications
| Method | Endpoint | Deskripsi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/bills` | Daftar tagihan rutin keluarga. |
| `POST` | `/api/v1/bills` | Membuat tagihan baru. |
| `GET` | `/api/v1/recurring-transactions` | Daftar jadwal transaksi berulang. |
| `POST` | `/api/v1/recurring-transactions` | Membuat jadwal transaksi berulang baru. |
| `GET` | `/api/v1/notifications` | Daftar notifikasi pengguna. |
| `POST` | `/api/v1/notifications/{id}/read` | Menandai notifikasi telah dibaca. |

### 2.11 Reports & Exports (`/api/v1/reports`)
| Method | Endpoint | Deskripsi |
| :--- | :--- | :--- |
| `GET` | `/api/v1/reports/summary` | Ringkasan eksekutif keuangan keluarga pada periode terpilih (`period`, `year`, `month`, `date_from`, `date_to`). |
| `GET` | `/api/v1/reports/income-expense` | Perbandingan pemasukan vs pengeluaran per hari/bulan (`group_by=day\|month`, alias `/reports/cashflow`). |
| `GET` | `/api/v1/reports/categories` | Rincian nominal dan persentase transaksi per kategori (`type=expense\|income`). |
| `GET` | `/api/v1/reports/wallets` | Ringkasan saldo rekening/dompet aktif (`total_included_balance`, `total_excluded_balance`, `total_all_balance`, menghormati visibilitas `shared`/`private`). |
| `GET` | `/api/v1/reports/members` | Laporan kontribusi pemasukan, pengeluaran, dan arus kas bersih per anggota keluarga (menghormati privasi transaksi `private`). |
| `GET` | `/api/v1/reports/export/pdf` | Mengekspor laporan keuangan keluarga ke dokumen **PDF** (`report.export` permission). |
| `GET` | `/api/v1/reports/export/excel` | Mengekspor laporan keuangan keluarga ke file **Excel (`.csv` UTF-8 BOM)** (`report.export` permission). |

### 2.12 Offline Synchronization (`/api/v1/sync`)
| Method | Endpoint | Deskripsi |
| :--- | :--- | :--- |
| `POST` | `/api/v1/sync/register-device` | Mendaftarkan perangkat ke sebuah keluarga dan menginisialisasi baris `sync_cursors`. |
| `POST` | `/api/v1/sync/push` | Mengirim batch operasi lokal (`transaction`, `wallet`, `category`, `budget`) dari perangkat ke server dengan pemeriksaan idempotensi per `operation_uuid`, isolasi *savepoint* non-blocking, dan deteksi konflik `base_revision` vs `server_revision`. |
| `GET` | `/api/v1/sync/pull` | Mengambil daftar perubahan (`sync_operations`) sejak cursor terakhir perangkat (`after_cursor`) menggunakan *monotonic server cursor* (menyaring entitas `private` anggota lain). |
| `POST` | `/api/v1/sync/acknowledge` | Mengonfirmasi bahwa perangkat telah berhasil menerapkan perubahan hingga cursor tertentu (`sync_cursors.last_acknowledged_cursor`). |
| `GET` | `/api/v1/sync/status` | Memeriksa posisi cursor perangkat dibandingkan dengan revisi terbaru server beserta jumlah `pending_pull_count`. |
| `GET` | `/api/v1/sync/bootstrap` | Mengunduh *snapshot* awal lengkap sebuah keluarga (`family`, `members`, `wallets`, `categories`, `transactions`, `budgets`) beserta `bootstrap_cursor` untuk inisialisasi perangkat baru atau *full resynchronization*. |
