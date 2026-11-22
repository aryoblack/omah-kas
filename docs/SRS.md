# Software Requirements Specification (SRS) — Family Finance

## 1. Pendahuluan

### 1.1 Tujuan Dokumen
Dokumen ini mendefinisikan spesifikasi kebutuhan perangkat lunak secara fungsional dan non-fungsional untuk **Family Finance** — aplikasi pencatat dan pengelola keuangan keluarga berbasis **Flutter (Offline-First Mobile)** dengan backend **Laravel REST API (`/api/v1`)** dan buku besar keuangan (**Immutable Financial Ledger / `wallet_entries`**).

### 1.2 Ruang Lingkup Produk
**Family Finance** memungkinkan beberapa anggota keluarga dalam satu atau lebih keluarga (*multi-family tenancy*) untuk mengelola keuangan rumah tangga secara kolaboratif maupun privat, tetap bekerja penuh saat tidak ada koneksi internet, dan menyinkronkan data secara otomatis ke server dengan jaminan integritas buku besar (*double-entry / immutable credit-debit ledger*).

### 1.3 Konvensi & Lokalisasi Default
- **Bahasa Utama**: Bahasa Indonesia (`id_ID`)
- **Mata Uang Default**: `IDR` (Indonesian Rupiah, disimpan dalam standar **ISO 4217** 3 karakter per keluarga)
- **Zona Waktu Default**: `Asia/Jakarta` (disimpan per keluarga dan dapat disesuaikan)
- **Target Platform**: Android & iOS

---

## 2. Modul Sistem (20 Modul Backend & Mobile)

Sistem dibagi menjadi 20 modul dengan batas tanggung jawab (*Separation of Concerns*) yang tegas:
1. **Authentication**: Registrasi, login, logout, pencabutan token Sanctum, dan sesi profil (`/auth/me`).
2. **User Management**: Pengelolaan profil pengguna, preferensi bahasa, zona waktu, dan keamanan akun.
3. **Family Management**: Pembuatan keluarga, pengaturan mata uang ISO 4217 & timezone keluarga, serta *family switching* (berpindah keluarga aktif).
4. **Family Members**: Manajemen daftar anggota keluarga, status keanggotaan, dan pengeluaran anggota (*member removal*).
5. **Family Invitations**: Undangan bergabung ke keluarga dengan kode undangan (*invitation code* yang di-hash), masa berlaku (*expiration*), dan penerimaan undangan.
6. **Roles and Permissions**: Sistem peran dinamis (`owner`, `admin`, `member`, `viewer`) berbasis tabel `family_roles`, `family_permissions`, dan `family_role_permissions`.
7. **Wallet Management**: Pengelolaan rekening bank, dompet tunai (`cash`), e-wallet, tabungan (`savings`), dan lainnya.
8. **Category Management**: Pengelolaan kategori pemasukan (`income`) dan pengeluaran (`expense`) baik bawaan sistem maupun kustom keluarga.
9. **Transaction Management**: Pencatatan pemasukan, pengeluaran, dan transfer antar-rekening beserta lampiran bukti transaksi (`transaction_attachments`).
10. **Financial Ledger (`wallet_entries`)**: Buku besar mutasi kredit/debit yang *immutable* (tidak dapat diubah langsung), mendukung *reversal entry* saat koreksi/penghapusan, serta *reconciliation* saldo.
11. **Budget Management**: Penyusunan anggaran bulanan (`budgets`, `budget_details`) dan pemantauan progres pemakaian anggaran (`/budgets/{id}/progress`).
12. **Savings Goals**: Pengelolaan target tabungan (`savings_goals`) dan riwayat mutasi setoran/penarikan tabungan (`savings_entries`).
13. **Debt Management**: Pencatatan utang (`payable`) dan piutang (`receivable`) beserta riwayat pembayaran cicilan (`debt_payments`).
14. **Bills Management**: Pengelolaan tagihan rutin (`bills`), jatuh tempo, dan pengingat pembayaran.
15. **Recurring Transactions**: Penjadwalan dan eksekusi otomatis transaksi berulang (`recurring_transactions`).
16. **Reports**: Ringkasan keuangan, perbandingan pemasukan vs pengeluaran, rincian kategori, serta ekspor laporan ke **PDF** dan **Excel**.
17. **Notifications**: Notifikasi dalam aplikasi dan *push notifications* (Firebase Cloud Messaging).
18. **Device Management**: Pendaftaran dan pemantauan perangkat pengguna (`devices`) serta pencabutan akses perangkat.
19. **Offline Synchronization**: Mesin sinkronisasi dua arah (`/sync/push`, `/sync/pull`, `/sync/acknowledge`, `/sync/status`, `/sync/bootstrap`) dengan *idempotency check* (`idempotency_keys`), *monotonic server cursor* (`sync_cursors`), dan *explicit conflict resolution*.
20. **Audit Logs**: Pencatatan jejak audit (`activity_logs`) atas seluruh operasi sensitif dan perubahan data keuangan.

---

## 3. Aturan Buku Besar Keuangan (Financial Ledger Rules)

Bagian ini adalah aturan bisnis paling kritis di dalam **Family Finance**:

### 3.1 Presisi Moneter
- Seluruh nominal uang wajib disimpan dengan tipe **`DECIMAL(18,2)`** di MySQL dan diproses menggunakan aritmetika presisi tetap (`bcmath` di PHP; integer minor unit / `Decimal` di Dart).
- **Dilarang keras** menggunakan tipe data *floating-point* (`float` / `double`) untuk perhitungan uang.
- Seluruh nominal transaksi dan mutasi ledger bernilai positif (`amount > 0`), dengan arah aliran dana ditentukan oleh `direction` (`credit` atau `debit`).

### 3.2 Buku Besar Mutasi Rekening (`wallet_entries`)
Setiap perubahan saldo rekening/dompet **wajib** berasal dari entri pada tabel `wallet_entries`. Saldo tidak boleh diubah secara langsung tanpa melalui ledger.

Rumus saldo rekening yang otoritatif:

$$\text{Saldo} = \text{Initial Balance} + \sum \text{Total Credit} - \sum \text{Total Debit}$$

1. **Pemasukan (`income`)**:
   - Menciptakan **1 entri `credit`** pada `wallet_entries` untuk rekening tujuan.
   - Menambah saldo rekening tujuan dan menambah laporan pemasukan keluarga.
2. **Pengeluaran (`expense`)**:
   - Menciptakan **1 entri `debit`** pada `wallet_entries` untuk rekening sumber.
   - Mengurangi saldo rekening sumber dan menambah laporan pengeluaran serta realisasi anggaran keluarga.
3. **Transfer Antar-Rekening (`transfer`)**:
   - Menciptakan **1 entri `debit`** pada rekening asal (`wallet_id`) dan **1 entri `credit`** pada rekening tujuan (`destination_wallet_id`) di dalam satu transaksi database atomik.
   - **Tidak boleh** dihitung sebagai pemasukan (`income`) maupun pengeluaran (`expense`) keluarga.

### 3.3 Immutability, Reversal Entry, & Reconciliation
- Baris pada `wallet_entries` bersifat **immutable** (tidak boleh di-*update* nominalnya atau di-*hard-delete*).
- **Koreksi atau Penghapusan Transaksi**:
  - Jika sebuah transaksi dihapus (*soft-deleted*) atau dikoreksi nominal/rekeningnya:
    1. Sistem membuat **Reversal Entry** pada `wallet_entries` (kebalikan dari entri asli: `credit` menjadi `debit`, atau `debit` menjadi `credit`, yang merujuk ke `reversed_entry_id`) untuk membatalkan dampak entri lama sambil mempertahankan histori audit.
    2. Jika transaksi tersebut dikoreksi (di-*update*), sistem kemudian membuat **Replacement Entry** (entri pengganti baru) sesuai nilai transaksi yang baru.
    3. Saldo akhir (`cached_balance`) diperbarui secara atomik sehingga selalu konsisten dengan rumus `Initial Balance + Total Credit - Total Debit`.
- **Reconciliation**:
  - Sistem menyediakan service dan command rekonsiliasi (`WalletReconciliationService`) untuk memverifikasi bahwa `wallets.cached_balance` sama persis dengan `opening_balance + SUM(credit) - SUM(debit)` dari `wallet_entries` dengan `row lock` (`SELECT ... FOR UPDATE`).

---

## 4. Manajemen Keluarga, Peran, & Privasi

### 4.1 Peran (Roles) & Izin (Permissions)
Setiap pengguna dapat bergabung di banyak keluarga. Di setiap keluarga, anggota memiliki peran (`owner`, `admin`, `member`, `viewer`) yang dipetakan melalui tabel `family_roles`, `family_permissions`, dan `family_role_permissions` (ditambah *override* izin tingkat anggota bila diperlukan):
- **Owner**: Hak penuh atas pengaturan keluarga, anggota, peran, rekening, transaksi, anggaran, tabungan, utang, dan laporan.
- **Admin**: Mengelola operasional keuangan keluarga, anggaran, rekening, dan undangan anggota sesuai permission.
- **Member**: Mencatat transaksi, mengelola transaksi milik sendiri, dan melihat keuangan bersama (`shared`).
- **Viewer**: Akses baca (*read-only*) terhadap data keuangan bersama yang diizinkan.

### 4.2 Shared Finance vs Private Finance
- **Shared (`shared`)**: Terlihat oleh anggota keluarga yang sama sesuai permission `transaction.view_shared`.
- **Private (`private`)**: Hanya terlihat oleh pembuat/pemiliknya (`owner_user_id`) atau peran yang secara eksplisit memiliki permission `transaction.view_private`. Transaksi `private` tidak boleh bocor ke anggota lain melalui daftar transaksi, laporan agregat, maupun sinkronisasi.
