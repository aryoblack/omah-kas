# Desain Sinkronisasi Offline-First (SYNC_DESIGN) — Family Finance

## 1. Tujuan & Prinsip Utama

1. **Zero-Latency Local UX**: Pengguna tidak pernah menunggu respons HTTP untuk melihat transaksi yang baru saja dicatat. Seluruh operasi tulis disimpan ke SQLite (**Drift**) terlebih dahulu, langsung memperbarui layar melalui *reactive stream*, kemudian dimasukkan ke antrean sinkronisasi (`local_sync_queue`).
2. **Monotonic Server Cursor**: Urutan sinkronisasi ditentukan oleh `sync_operations.id` (`BIGINT AUTO_INCREMENT`) di server, **bukan** oleh jam perangkat (*client timestamp*).
3. **No Blind Last-Write-Wins (LWW) on Financial Data**: Data keuangan tidak boleh ditimpa secara membabi buta jika terjadi perubahan serentak di dua perangkat pada revisi yang sama. Konflik wajib dideteksi secara eksplisit melalui nomor `revision`.
4. **Non-Blocking Queue Resilience**: Kegagalan validasi atau konflik pada satu operasi di antrean tidak boleh menghentikan pemrosesan operasi independen lainnya di dalam antrean selamanya.

---

## 2. Siklus Hidup Sinkronisasi End-to-End

```mermaid
sequenceDiagram
    participant User as Pengguna
    participant Drift as Drift SQLite & Local Queue
    participant SyncMgr as Flutter SyncManager
    participant API as Laravel Sync API (/api/v1/sync/*)
    participant Ledger as MySQL Ledger & sync_operations

    User->>Drift: 1. Simpan Transaksi Baru (UUID dibuat di perangkat)
    Note over Drift: Simpan local_transactions (sync_status=pending)<br/>Hitung proyeksi local_wallet_entries<br/>Masukkan ke local_sync_queue
    Drift-->>User: 2. UI terbarui seketika

    SyncMgr->>Drift: 3. Ambil operasi berstatus pending/retryable
    SyncMgr->>API: 4. POST /api/v1/sync/push (X-Idempotency-Key)
    API->>Ledger: 5. Cek idempotency_keys & validasi keanggotaan keluarga
    alt Operasi Valid & base_revision == server_revision
        Ledger->>Ledger: Tulis transactions + wallet_entries + sync_operations
        Ledger-->>API: status = applied, new_revision, server_cursor
    else Konflik Revisi (base_revision < server_revision)
        Ledger-->>API: status = conflict, server_record, server_revision
    else Error Validasi Bisnis
        Ledger-->>API: status = rejected, error_code, errors
    end
    API-->>SyncMgr: 6. Kembalikan hasil per operasi
    SyncMgr->>Drift: 7. Update status lokal (synced / conflict / failed)

    SyncMgr->>API: 8. GET /api/v1/sync/pull?after_cursor=X
    API-->>SyncMgr: 9. Daftar sync_operations terbaru + latest_cursor
    SyncMgr->>Drift: 10. Terapkan perubahan ke SQLite & simpan cursor
    SyncMgr->>API: 11. POST /api/v1/sync/acknowledge (cursor=latest_cursor)
```

---

## 3. Spesifikasi Lima Endpoint Sinkronisasi

### 3.1 `GET /api/v1/sync/bootstrap`
Digunakan saat perangkat baru pertama kali masuk ke sebuah keluarga atau saat pengguna menjalankan **Full Resynchronization**:
- Mengembalikan *snapshot* lengkap data aktif keluarga yang diizinkan bagi pengguna tersebut:
  - `family`, `members`, `roles`, `permissions`
  - `wallets`, `categories`
  - `transactions` (disaring sesuai visibilitas `shared`/`private`), `recent_wallet_entries`
  - `budgets`, `budget_details`, `savings_goals`, `debts`, `bills`, `recurring_transactions`
  - `bootstrap_cursor`: Nilai `MAX(id)` dari `sync_operations` pada saat *snapshot* diambil.

### 3.2 `POST /api/v1/sync/push`
Mengirimkan kumpulan operasi dari antrean perangkat (`local_sync_queue`):
- Setiap item operasi memiliki:
  - `operation_uuid` (digunakan juga untuk pemeriksaan idempotensi per operasi)
  - `entity_type`, `entity_uuid`, `action` (`upsert` | `delete`)
  - `base_revision` (`0` untuk entitas baru, atau nilai `revision` terakhir yang diketahui perangkat)
  - `payload` (data entitas)
- Server memproses setiap item operasi di dalam *savepoint* / transaksi terisolasi sehingga jika item ke-2 mengalami `conflict` atau `rejected`, item ke-1 dan ke-3 yang valid tetap berhasil disimpan (`applied`).

### 3.3 `GET /api/v1/sync/pull`
Mengambil perubahan inkremental dari tabel `sync_operations`:
- Parameter: `after_cursor` (`BIGINT`), `limit` (default `100`, maks `500`).
- Server menyaring `sync_operations` milik `family_id` aktif dengan `id > after_cursor` dan menyaring entitas `private` yang bukan hak pengguna.
- Mengembalikan array `operations`, `next_cursor`, dan boolean `has_more`.

### 3.4 `POST /api/v1/sync/acknowledge`
Setelah perangkat berhasil menulis seluruh perubahan dari `/sync/pull` ke SQLite:
- Perangkat mengirim `last_acknowledged_cursor` dan `device_uuid`.
- Server memperbarui tabel `sync_cursors` untuk pasangan `(family_id, device_id)`. Informasi ini memungkinkan server memantau kesehatan sinkronisasi tiap perangkat.

### 3.5 `GET /api/v1/sync/status`
Mengembalikan:
- `device_last_acknowledged_cursor`
- `family_latest_cursor`
- `pending_pull_count`
- `last_pushed_at` & `last_pulled_at`

---

## 4. Deteksi & Penyelesaian Konflik (Conflict Resolution)

### 4.1 Kapan Konflik Terjadi?
1. **Push Conflict**: Perangkat A mengirim perubahan transaksi `T1` dengan `base_revision = 2`, tetapi di server transaksi `T1` sudah berada pada `revision = 3` (karena baru saja diubah oleh Perangkat B) atau telah dihapus (`deleted_at IS NOT NULL`).
2. **Pull Overlap Conflict**: Saat perangkat menarik perubahan dari `/sync/pull`, ditemukan perubahan server untuk `entity_uuid` yang saat ini masih memiliki operasi `pending` di `local_sync_queue` perangkat.

### 4.2 Penanganan Eksplisit Tanpa Kehilangan Data
- Operasi yang mengalami konflik dipindahkan statusnya menjadi `conflict` dan disimpan ke tabel lokal `local_sync_conflicts` (menyimpan `local_payload`, `server_payload`, `local_revision`, `server_revision`).
- Operasi tersebut **tidak memblokir** operasi lain di `local_sync_queue` (kecuali operasi berikutnya yang bergantung langsung pada `entity_uuid` yang sama).
- Pengguna diberi notifikasi pada `SyncStatusIndicator` dan dapat membuka layar **Resolusi Konflik** untuk memilih:
  1. **Pertahankan Versi Server**: Menerima data server, membatalkan perubahan lokal pada entitas tersebut, dan menyelaraskan saldo lokal.
  2. **Terapkan Versi Perangkat Ini**: Mengirim ulang perubahan lokal dengan `base_revision = server_revision` sehingga server mengeksekusi *reversal entry* atas versi lama dan mencatat *replacement entry* baru di `wallet_entries` secara sah.
