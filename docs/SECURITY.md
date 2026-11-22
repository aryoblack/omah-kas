# Arsitektur Keamanan & Otorisasi — Family Finance

## 1. Otentikasi & Manajemen Sesi Perangkat

1. **Laravel Sanctum Token**:
   - Setiap login atau registrasi menerbitkan token Sanctum yang terikat ke satu baris `user_devices`.
   - Token disimpan di perangkat mobile hanya di dalam **`flutter_secure_storage`** (Keystore di Android, Keychain di iOS) dan tidak pernah disimpan di `SharedPreferences` biasa.
2. **Keamanan Lokal Perangkat (`local_auth`)**:
   - Aplikasi mobile mendukung penguncian aplikasi menggunakan Biometrik (Sidik Jari / Face ID) atau PIN lokal saat aplikasi dibuka kembali.
3. **Manajemen Sesi**:
   - Pengguna dapat mencabut akses perangkat tertentu atau menjalankan `POST /api/v1/auth/logout-all` jika perangkat hilang.

---

## 2. Isolasi Data Multi-Keluarga (Zero Client Trust)

1. **Verifikasi Keanggotaan Server-Side**:
   - Server **tidak pernah** mempercayai nilai `family_id`, `role`, atau `permissions` yang dikirim dari body atau header client.
   - Setiap request ke `/api/v1/families/{id}/*` atau `/api/v1/transactions/{uuid}` diverifikasi melalui middleware `EnsureFamilyMembership` dan Laravel `Policies` dengan memeriksa tabel `family_members` untuk pasangan `(family_id, auth()->id())`.
2. **Validasi Lintas Entitas**:
   - Saat mencatat transaksi, server memverifikasi bahwa `wallet_id`, `destination_wallet_id`, dan `category_id` benar-benar milik `family_id` yang sama. Upaya menautkan dompet dari keluarga lain ditolak dengan HTTP `403 Forbidden` / `422 Unprocessable Entity`.

---

## 3. Perlindungan Privasi Transaksi (`shared` vs `private`)

1. **Akses Individual**:
   - Transaksi dengan `visibility = 'private'` hanya dapat diakses oleh:
     - Pemilik transaksi (`owner_user_id === auth()->id()`), atau
     - Anggota keluarga yang sama yang memiliki flag `can_view_private_transactions === true` di tabel `family_members`.
2. **Akses Agregat & Laporan**:
   - Query pada `Dashboard`, `Reports` (`/reports/summary`, `/reports/cashflow`, `/reports/categories`), dan perhitungan progres anggaran menerapkan *scope* visibilitas yang sama sehingga nominal transaksi pribadi tidak bocor melalui selisih angka agregat kepada anggota yang tidak memiliki izin.
3. **Sinkronisasi (`/sync/pull`)**:
   - Stream perubahan `sync_changes` menyaring baris bertipe `private` sebelum dikirim ke perangkat anggota lain yang tidak berwenang.

---

## 4. Keamanan File Lampiran (Private File Storage)

1. **Penyimpanan Privat**:
   - Seluruh lampiran bukti transaksi disimpan pada disk `local` / `private` (`storage/app/private/families/{family_uuid}/attachments/`), bukan di dalam folder `public/`.
2. **Validasi Unggahan Ketat**:
   - Membatasi ekstensi dan MIME type yang diizinkan (`image/jpeg`, `image/png`, `image/webp`, `application/pdf`).
   - Membatasi ukuran maksimum file (misal maks. 5 MB per lampiran).
   - Menghitung checksum SHA-256 dan menamai ulang file dengan UUID acak untuk mencegah *path traversal*.
3. **Unduhan Terotorisasi**:
   - File hanya dapat diunduh melalui endpoint `GET /api/v1/attachments/{uuid}/download` yang memeriksa `TransactionPolicy::view` terlebih dahulu.

---

## 5. Perlindungan Operasional, Audit, & Log

1. **Sanitasi Log**:
   - Password, token otentikasi (`Bearer`), dan kode undangan (`invitation_token`) tidak pernah ditulis ke dalam file log maupun `activity_logs`.
   - Kode undangan keluarga disimpan sebagai hash SHA-256 (`token_hash`) di database.
2. **Penanganan Eksepsi Aman**:
   - Pada mode produksi (`APP_DEBUG=false`), seluruh eksepsi internal atau `QueryException` database ditangkap oleh *exception handler* global dan dikembalikan sebagai respons JSON generik terstruktur tanpa membocorkan struktur SQL atau *stack trace*.
3. **Rate Limiting**:
   - Endpoint login/registrasi dibatasi ketat (misal 5 percobaan per menit per IP/email).
   - Endpoint API umum dan sinkronisasi dilindungi oleh *rate limiter* berbasis pengguna.
4. **Audit Trail (`activity_logs`)**:
   - Setiap pembuatan, pengubahan, penghapusan transaksi, perubahan izin anggota, dan resolusi konflik dicatat di `activity_logs` beserta `user_id`, `device_uuid`, nilai lama, dan nilai baru.
