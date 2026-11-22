# Protokol Sinkronisasi Offline-First — Family Finance

## 1. Prinsip Desain Sinkronisasi

1. **Local-First Experience**: Pengguna dapat membuat, mengubah, dan menghapus transaksi saat *offline*. SQLite lokal (melalui **Drift**) langsung diperbarui dan UI merespons seketika.
2. **Server Authoritative**: Server Laravel/MySQL adalah sumber kebenaran otoritatif (*authoritative source of truth*) untuk validasi aturan bisnis akhir, otorisasi peran keluarga, urutan buku besar, dan penyelesaian konflik.
3. **Monotonic Server Cursor**: Sinkronisasi unduh (`/sync/pull`) **tidak pernah** mengandalkan kolom `updated_at` (karena jam antar-perangkat dapat melenceng / *clock skew*). Sebaliknya, setiap mutasi di server menghasilkan baris baru di tabel `sync_changes` dengan `id` (`BIGINT AUTO_INCREMENT`) yang naik secara monotonik sebagai `cursor`.
4. **Never Silently Overwrite**: Jika perangkat mencoba mengubah entitas yang sudah diubah oleh perangkat lain di server (`base_version < server_version`), server menolak menimpa secara diam-diam dan mengembalikan status `conflict` beserta data versi server terkini.

---

## 2. Siklus Hidup Status Sinkronisasi (`SyncState`)

Setiap record lokal dan entri `sync_outbox` di Flutter memiliki salah satu status berikut:
- `pending`: Perubahan telah disimpan di SQLite lokal dan menunggu dikirim ke server.
- `syncing`: Sedang dikirim dalam request `/api/v1/sync/push` yang aktif.
- `synced`: Telah dikonfirmasi oleh server dan memiliki `server_version` terbaru.
- `failed`: Gagal karena kesalahan jaringan sementara atau validasi; dijadwalkan untuk *retry* dengan *exponential backoff* (atau perbaikan pengguna jika kesalahan validasi 422).
- `conflict`: Terjadi benturan versi dengan perubahan dari perangkat lain; membutuhkan resolusi konflik melalui antarmuka pengguna (*Conflict Resolution UI*).

---

## 3. Alur Push Synchronization (`POST /api/v1/sync/push`)

```mermaid
sequenceDiagram
    participant UI as Flutter UI
    participant DB as Drift SQLite + Outbox
    participant Engine as Flutter SyncEngine
    participant API as Laravel /api/v1/sync/push
    participant MySQL as MySQL Ledger + sync_changes

    UI->>DB: 1. Buat/Ubah Transaksi (Atomic Local TX)
    Note over DB: Simpan ke local_transactions (status=pending)<br/>Update local_wallets cached_balance<br/>Tambah baris ke sync_outbox
    DB-->>UI: 2. Stream Emit (UI langsung terbarui)
    Engine->>DB: 3. Ambil batch sync_outbox (status=pending)
    Engine->>API: 4. POST /sync/push (operations batch + idempotency_key)
    API->>MySQL: 5. Cek idempotency_key & izin family_members
    alt Idempotency Key sudah pernah diproses
        MySQL-->>API: Ambil hasil sebelumnya
    else Versi cocok (base_version == server_version)
        API->>MySQL: Terapkan mutasi + Reconcile Wallet + Tulis sync_changes
        MySQL-->>API: Sukses (new_version, new_cursor)
    else Versi bentrok (base_version < server_version)
        MySQL-->>API: Konflik (kembalikan server_record)
    end
    API-->>Engine: 6. Respons per operasi (applied / conflict / rejected)
    Engine->>DB: 7. Update status (synced / conflict) & bersihkan outbox
```

### 3.1 Struktur Payload `POST /api/v1/sync/push`
```json
{
  "family_uuid": "01934f80-0000-7000-8000-000000000001",
  "device_uuid": "01934f80-aaaa-7000-8000-000000000099",
  "operations": [
    {
      "operation_uuid": "01934f95-1111-7000-8000-000000000101",
      "idempotency_key": "01934f95-1111-7000-8000-000000000101",
      "entity_type": "transaction",
      "entity_uuid": "01934f90-7b2a-7111-8a00-123456789abc",
      "operation": "upsert",
      "base_version": 1,
      "client_timestamp": "2026-11-22T08:30:00+07:00",
      "payload": {
        "type": "expense",
        "visibility": "shared",
        "wallet_uuid": "01934f88-1111-7000-8000-000000000001",
        "category_uuid": "01934f89-3333-7000-8000-000000000010",
        "amount": "75000.00",
        "transaction_date": "2026-11-22T08:29:00+07:00",
        "description": "Sarapan keluarga"
      }
    }
  ]
}
```

### 3.2 Struktur Respons `POST /api/v1/sync/push`
```json
{
  "success": true,
  "data": {
    "results": [
      {
        "operation_uuid": "01934f95-1111-7000-8000-000000000101",
        "entity_uuid": "01934f90-7b2a-7111-8a00-123456789abc",
        "status": "applied",
        "server_version": 2,
        "cursor": 1042,
        "server_record": {}
      }
    ],
    "latest_server_cursor": 1042
  }
}
```

---

## 4. Alur Pull Synchronization (`GET /api/v1/sync/pull`)

1. Perangkat mengirim request:
   `GET /api/v1/sync/pull?family_uuid=<uuid>&device_uuid=<uuid>&after_cursor=1020&limit=100`
2. Server memverifikasi bahwa pengguna adalah anggota aktif keluarga tersebut.
3. Server mengambil baris dari `sync_changes` dengan kriteria:
   - `family_id = <family.id>`
   - `id > after_cursor`
   - **Filter Privasi Ketat**: Baris dengan `visibility = 'private'` hanya disertakan jika `owner_user_id == auth()->id()` atau pengguna memiliki izin `can_view_private_transactions = true`.
4. Server mengembalikan daftar perubahan terurut berdasarkan `id ASC` beserta `next_cursor` dan flag `has_more`.
5. Di sisi Flutter:
   - Jika suatu `entity_uuid` tidak memiliki perubahan lokal yang masih `pending` di `sync_outbox`, perubahan server langsung diterapkan (`upsert` atau `delete` pada SQLite).
   - Jika `entity_uuid` tersebut sedang memiliki perubahan lokal `pending` di `sync_outbox`, mesin sinkronisasi menandai record tersebut sebagai `conflict` dan menyimpan kedua versi ke tabel `sync_conflicts`.
   - Setelah seluruh batch berhasil ditulis ke SQLite, `last_server_cursor` di tabel `sync_metadata` diperbarui.

---

## 5. Penanganan Konflik (Conflict Resolution)

Ketika terjadi konflik (`status == 'conflict'`):
1. **Penyimpanan Non-Destruktif**:
   - Versi perubahan lokal tetap tersimpan di `sync_conflicts.local_payload_json`.
   - Versi otoritatif server disimpan di `sync_conflicts.server_payload_json`.
2. **Indikator Visual**:
   - `SyncStatusIndicator` di Dashboard menampilkan peringatan adanya konflik yang perlu ditinjau.
   - Layar **Resolusi Konflik** menampilkan perbandingan berdampingan (*side-by-side*) dalam Bahasa Indonesia: nominal, dompet, kategori, tanggal, dan catatan antara **"Versi Perangkat Ini"** dan **"Versi Server"**.
3. **Pilihan Resolusi Pengguna**:
   - **Gunakan Versi Server**: Membatalkan perubahan lokal, menerapkan `server_payload_json` beserta `server_version`, dan menghitung ulang saldo lokal.
   - **Gunakan Versi Perangkat Ini**: Mengirimkan operasi `upsert` baru ke server dengan `base_version = server_version` sehingga perubahan lokal diterapkan di atas versi server terbaru secara sah.

---

## 6. Retry & Pemulihan Setelah Restart

- **Exponential Backoff with Jitter**: Jika terjadi kegagalan jaringan atau HTTP 5xx, `retry_count` dinaikkan dan `next_retry_at` dihitung dengan rumus:
  $$\text{Delay} = \min(300, 2^{\text{retry\_count}} \times 5) + \text{random}(0, 3)\text{ detik}$$
- **Ketahanan Restart**: Karena `sync_outbox` dan `sync_metadata` berada di SQLite permanen, saat aplikasi ditutup paksa atau perangkat mati, status `syncing` yang terputus akan di-*reset* kembali ke `pending` saat inisialisasi `SyncEngine` pada *startup* berikutnya dan diproses secara aman berkat `idempotency_key`.
