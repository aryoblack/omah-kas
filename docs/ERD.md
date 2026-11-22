# Entity-Relationship Diagram (ERD) — Family Finance

Diagram di bawah ini menggambarkan struktur 25 tabel utama pada database **MySQL 8.0** di sisi server, termasuk sistem RBAC keluarga (`family_roles`, `family_permissions`, `family_role_permissions`), buku besar mutasi rekening (`wallet_entries`), tabungan (`savings_entries`), dan sinkronisasi (`sync_operations`, `sync_cursors`, `idempotency_keys`).

```mermaid
erDiagram
    users ||--o{ devices : "mendaftarkan"
    users ||--o{ family_members : "tergabung dalam"
    users ||--o{ transactions : "membuat"
    users ||--o{ notifications : "menerima"
    users ||--o{ activity_logs : "melakukan"

    families ||--o{ family_members : "memiliki anggota"
    families ||--o{ family_roles : "mendefinisikan peran"
    families ||--o{ family_invitations : "mengirim undangan"
    families ||--o{ wallets : "memiliki rekening/dompet"
    families ||--o{ categories : "memiliki kategori"
    families ||--o{ transactions : "mencatat transaksi"
    families ||--o{ wallet_entries : "merekam mutasi ledger"
    families ||--o{ budgets : "menyusun anggaran"
    families ||--o{ savings_goals : "memiliki target tabungan"
    families ||--o{ debts : "mencatat utang/piutang"
    families ||--o{ bills : "mengelola tagihan"
    families ||--o{ recurring_transactions : "menjadwalkan"
    families ||--o{ sync_operations : "merekam log operasi sync"
    families ||--o{ sync_cursors : "melacak posisi cursor perangkat"
    families ||--o{ idempotency_keys : "menjaga idempotensi"
    families ||--o{ activity_logs : "merekam audit"

    family_roles ||--o{ family_role_permissions : "memiliki izin"
    family_permissions ||--o{ family_role_permissions : "diberikan ke peran"
    family_roles ||--o{ family_members : "ditugaskan ke anggota"

    wallets ||--o{ transactions : "sumber/tujuan utama (wallet_id)"
    wallets ||--o{ transactions : "tujuan transfer (destination_wallet_id)"
    wallets ||--o{ wallet_entries : "buku besar mutasi (immutable)"
    categories ||--o{ transactions : "mengklasifikasikan"
    transactions ||--o{ wallet_entries : "menghasilkan entri kredit/debit"
    transactions ||--o{ transaction_attachments : "melampirkan dokumen"

    budgets ||--o{ budget_details : "rincian anggaran kategori"
    categories ||--o{ budget_details : "dianggarkan pada"

    savings_goals ||--o{ savings_entries : "mencatat mutasi tabungan"
    wallets ||--o{ savings_goals : "rekening tabungan (linked_wallet_id)"
    transactions ||--o| savings_entries : "tertaut ke transaksi"

    debts ||--o{ debt_payments : "mencatat pembayaran"
    transactions ||--o| debt_payments : "tertaut ke transaksi"

    devices ||--o{ sync_cursors : "memiliki cursor sinkronisasi"

    users {
        bigint id PK
        char(36) uuid UK
        string name
        string email UK
        string password
        string phone
        string locale
        string timezone
        timestamp email_verified_at
        timestamps created_at_updated_at
        timestamp deleted_at
    }

    families {
        bigint id PK
        char(36) uuid UK
        string name
        char(3) currency_code "ISO 4217 (IDR)"
        string timezone "Asia/Jakarta"
        bigint owner_user_id FK
        timestamps created_at_updated_at
        timestamp deleted_at
    }

    family_roles {
        bigint id PK
        char(36) uuid UK
        bigint family_id FK "Nullable for system default roles"
        string slug "owner, admin, member, viewer"
        string name
        boolean is_system
        timestamps created_at_updated_at
    }

    family_permissions {
        bigint id PK
        string slug UK
        string name
        string module
        timestamps created_at_updated_at
    }

    family_role_permissions {
        bigint id PK
        bigint family_role_id FK
        bigint family_permission_id FK
        timestamps created_at_updated_at
    }

    family_members {
        bigint id PK
        char(36) uuid UK
        bigint family_id FK
        bigint user_id FK
        bigint family_role_id FK
        string role_slug "owner, admin, member, viewer"
        json custom_permissions_json
        string status "active, removed"
        timestamp joined_at
        timestamps created_at_updated_at
        timestamp deleted_at
    }

    devices {
        bigint id PK
        char(36) uuid UK
        bigint user_id FK
        string device_identifier
        string device_name
        string platform "android, ios"
        string app_version
        string fcm_token
        timestamp last_active_at
        timestamp revoked_at
        timestamps created_at_updated_at
    }

    wallets {
        bigint id PK
        char(36) uuid UK
        bigint family_id FK
        string name
        string type "cash, bank, e-wallet, savings, other"
        char(3) currency_code "ISO 4217"
        decimal(18_2) initial_balance
        decimal(18_2) cached_balance
        boolean is_archived
        bigint revision
        timestamps created_at_updated_at
        timestamp deleted_at
    }

    transactions {
        bigint id PK
        char(36) uuid UK
        bigint family_id FK
        bigint wallet_id FK
        bigint destination_wallet_id FK
        bigint category_id FK
        bigint created_by_user_id FK
        bigint owner_user_id FK
        string type "income, expense, transfer"
        string visibility "shared, private"
        decimal(18_2) amount
        datetime transaction_date
        string description
        text notes
        bigint revision
        timestamps created_at_updated_at
        timestamp deleted_at
    }

    wallet_entries {
        bigint id PK
        char(36) uuid UK
        bigint family_id FK
        bigint wallet_id FK
        bigint transaction_id FK
        bigint reversed_entry_id FK "Self-FK for reversal"
        string entry_type "transaction, transfer_out, transfer_in, reversal, adjustment"
        string direction "credit, debit"
        decimal(18_2) amount
        decimal(18_2) balance_after
        datetime occurred_at
        string description
        timestamp created_at
    }

    savings_goals {
        bigint id PK
        char(36) uuid UK
        bigint family_id FK
        bigint linked_wallet_id FK
        string name
        decimal(18_2) target_amount
        decimal(18_2) current_amount
        date target_date
        string status
        bigint revision
        timestamps created_at_updated_at
        timestamp deleted_at
    }

    savings_entries {
        bigint id PK
        char(36) uuid UK
        bigint family_id FK
        bigint savings_goal_id FK
        bigint wallet_id FK
        bigint transaction_id FK
        string direction "credit, debit"
        decimal(18_2) amount
        datetime entry_date
        string notes
        bigint revision
        timestamps created_at_updated_at
        timestamp deleted_at
    }

    sync_operations {
        bigint id PK "Monotonic Server Revision / Cursor"
        char(36) operation_uuid UK
        bigint family_id FK
        bigint user_id FK
        bigint device_id FK
        string entity_type
        char(36) entity_uuid
        string visibility "shared, private"
        bigint owner_user_id FK
        string action "upsert, delete"
        bigint entity_revision
        json payload
        timestamp created_at
    }

    sync_cursors {
        bigint id PK
        char(36) uuid UK
        bigint family_id FK
        bigint device_id FK
        bigint last_acknowledged_cursor
        timestamp last_pushed_at
        timestamp last_pulled_at
        timestamps created_at_updated_at
    }

    idempotency_keys {
        bigint id PK
        string key_hash UK
        bigint family_id FK
        bigint user_id FK
        string endpoint
        smallint response_code
        json response_body
        timestamp expires_at
        timestamp created_at
    }
```
