# Spesifikasi Database — Family Finance

## 1. Ketentuan Umum Database Server (MySQL 8.0)

1. **Primary Key & Identitas Sinkronisasi**:
   - Setiap tabel menggunakan `id` (`BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY`) untuk relasi *foreign key* internal yang cepat dan efisien.
   - Setiap entitas bisnis dan transaksi menggunakan `uuid` (`CHAR(36) NOT NULL UNIQUE`) yang dapat dibangkitkan di perangkat mobile (*UUIDv7 / UUIDv4*) sebagai identitas lintas perangkat.
2. **Representasi Nilai Uang**:
   - Seluruh kolom nominal uang menggunakan **`DECIMAL(18,2) NOT NULL`**.
   - Tidak ada penggunaan `FLOAT` atau `DOUBLE`.
3. **Standar Mata Uang & Zona Waktu Keluarga**:
   - Mata uang disimpan dalam format **ISO 4217** (`CHAR(3)`, default `'IDR'`).
   - Zona waktu keluarga disimpan dalam format IANA Timezone (`VARCHAR(64)`, default `'Asia/Jakarta'`).
4. **Kebijakan Foreign Key & Larangan Cascading Delete Keuangan**:
   - Seluruh *foreign key* pada entitas keuangan menggunakan **`ON DELETE RESTRICT`** (bukan `ON DELETE CASCADE`) untuk menjamin tidak ada data transaksi atau buku besar (`wallet_entries`) yang terhapus secara tidak sengaja ketika data induk dinonaktifkan.
   - Penghapusan entitas bisnis menggunakan **Soft Delete (`deleted_at`)**.
5. **Family Scope Wajib**:
   - Seluruh tabel bisnis dan keuangan memiliki kolom `family_id` (`BIGINT UNSIGNED NOT NULL`) dengan indeks komposit yang diawali oleh `family_id`.

---

## 2. Spesifikasi 25 Tabel Utama Server (MySQL)

### 2.1 Otentikasi & Perangkat
1. **`users`**:
   - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `name`, `email` (UNIQUE), `password`, `phone`, `avatar_path`, `default_family_id` (BIGINT NULL), `locale` (default `'id'`), `timezone` (default `'Asia/Jakarta'`), `email_verified_at`, `created_at`, `updated_at`, `deleted_at`.
2. **`personal_access_tokens`** (Tabel standar Laravel Sanctum):
   - `id`, `tokenable_type`, `tokenable_id`, `name`, `token` (UNIQUE), `abilities`, `last_used_at`, `expires_at`, `created_at`, `updated_at`.
3. **`devices`**:
   - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `user_id` (FK `users.id`), `device_identifier` (VARCHAR(128)), `device_name`, `platform` (`android`, `ios`, `web`), `os_version`, `app_version`, `fcm_token` ( nullable), `last_active_at`, `revoked_at`, `created_at`, `updated_at`.
   - **Index**: `UNIQUE (user_id, device_identifier)`.

### 2.2 Keluarga, Peran, Izin, & Undangan
4. **`families`**:
   - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `name`, `description`, `currency_code` (`CHAR(3)` default `'IDR'`), `timezone` (`VARCHAR(64)` default `'Asia/Jakarta'`), `owner_user_id` (FK `users.id`), `created_at`, `updated_at`, `deleted_at`.
5. **`family_roles`**:
   - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id` nullable — `NULL` untuk 4 peran standar sistem: `owner`, `admin`, `member`, `viewer`, atau terisi untuk peran kustom keluarga), `slug`, `name`, `description`, `is_system` (`BOOLEAN`), `created_at`, `updated_at`.
   - **Index**: `UNIQUE (family_id, slug)`.
6. **`family_permissions`**:
   - `id` (BIGINT PK), `slug` (VARCHAR(100) UNIQUE — contoh: `wallet.view`, `wallet.manage`, `transaction.view_shared`, `transaction.view_private`, `transaction.create`, `transaction.update_own`, `transaction.update_any`, `transaction.delete`, `budget.manage`, `savings.manage`, `debt.manage`, `bill.manage`, `report.view`, `report.export`, `member.manage`, `family.manage`), `name`, `module`, `description`, `created_at`, `updated_at`.
7. **`family_role_permissions`**:
   - `id` (BIGINT PK), `family_role_id` (FK `family_roles.id`), `family_permission_id` (FK `family_permissions.id`), `created_at`, `updated_at`.
   - **Unique**: `UNIQUE (family_role_id, family_permission_id)`.
8. **`family_members`**:
   - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `user_id` (FK `users.id`), `family_role_id` (FK `family_roles.id`), `role_slug` (`owner`, `admin`, `member`, `viewer`), `custom_permissions_json` (`JSON` nullable untuk *override* izin spesifik anggota), `status` (`active`, `removed`), `joined_at`, `removed_at`, `created_at`, `updated_at`, `deleted_at`.
   - **Unique**: `UNIQUE (family_id, user_id)`.
9. **`family_invitations`**:
   - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `invited_by_user_id` (FK `users.id`), `family_role_id` (FK `family_roles.id`), `email` (nullable), `invitation_code_hash` (CHAR(64) UNIQUE — SHA-256 hash), `code_prefix` (CHAR(6) untuk identifikasi tampilan), `status` (`pending`, `accepted`, `expired`, `revoked`), `expires_at`, `accepted_by_user_id` (FK `users.id` nullable), `accepted_at`, `created_at`, `updated_at`.
   - **Index**: `INDEX (family_id, status, expires_at)`.

### 2.3 Rekening, Kategori, Transaksi, & Buku Besar (Financial Ledger)
10. **`wallets`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `created_by_user_id` (FK `users.id`), `owner_user_id` (FK `users.id` nullable), `name`, `type` (`cash`, `bank`, `e-wallet`, `savings`, `other`), `visibility` (`shared`, `private`), `currency_code` (`CHAR(3)` default `'IDR'`), `account_number`, `institution_name`, `initial_balance` (`DECIMAL(18,2)` default `0.00`), `cached_balance` (`DECIMAL(18,2)` default `0.00`), `color`, `icon`, `is_excluded_from_total` (`BOOLEAN` default `false`), `is_archived` (`BOOLEAN` default `false`), `revision` (`BIGINT UNSIGNED` default `1`), `created_at`, `updated_at`, `deleted_at`.
    - **Indexes**: `INDEX (family_id, is_archived)`, `INDEX (family_id, type)`, `INDEX (family_id, visibility, owner_user_id)`.
11. **`categories`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id` nullable untuk template bawaan), `parent_id` (FK `categories.id` nullable), `name`, `type` (`income`, `expense`), `icon`, `color`, `is_system` (`BOOLEAN`), `sort_order` (`INT`), `revision` (`BIGINT UNSIGNED` default `1`), `created_at`, `updated_at`, `deleted_at`.
    - **Index**: `INDEX (family_id, type, sort_order)`.
12. **`transactions`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `wallet_id` (FK `wallets.id`), `destination_wallet_id` (FK `wallets.id` nullable — diisi untuk `type = 'transfer'`), `category_id` (FK `categories.id` nullable — diisi untuk `income` dan `expense`), `created_by_user_id` (FK `users.id`), `owner_user_id` (FK `users.id` — pemilik transaksi terutama untuk `visibility = 'private'`), `type` (`income`, `expense`, `transfer`), `visibility` (`shared`, `private`), `amount` (`DECIMAL(18,2)`), `transaction_date` (`DATETIME`), `description`, `notes`, `reference_number`, `revision` (`BIGINT UNSIGNED` default `1`), `created_at`, `updated_at`, `deleted_at`.
    - **Indexes**:
      - `INDEX idx_tx_family_date (family_id, transaction_date)`
      - `INDEX idx_tx_family_wallet (family_id, wallet_id, transaction_date)`
      - `INDEX idx_tx_family_dest_wallet (family_id, destination_wallet_id, transaction_date)`
      - `INDEX idx_tx_family_category (family_id, category_id, transaction_date)`
      - `INDEX idx_tx_family_visibility (family_id, visibility, owner_user_id)`
13. **`wallet_entries`** (**Immutable Financial Ledger**):
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `wallet_id` (FK `wallets.id`), `transaction_id` (FK `transactions.id` nullable), `reversed_entry_id` (FK `wallet_entries.id` nullable — merujuk ke entri yang dibatalkan bila baris ini adalah *reversal*), `created_by_user_id` (FK `users.id`), `entry_type` (`income`, `expense`, `transfer_out`, `transfer_in`, `reversal`, `adjustment`), `direction` (`credit`, `debit`), `amount` (`DECIMAL(18,2)` — selalu `> 0`), `balance_before` (`DECIMAL(18,2)`), `balance_after` (`DECIMAL(18,2)`), `occurred_at` (`DATETIME`), `description`, `created_at` (`TIMESTAMP`).
    - **Catatan Penting**: Tabel ini **tidak memiliki** `updated_at` maupun `deleted_at` karena bersifat *append-only immutable ledger*.
    - **Indexes**:
      - `INDEX idx_ledger_wallet_date (family_id, wallet_id, occurred_at, id)`
      - `INDEX idx_ledger_transaction (transaction_id)`
14. **`transaction_attachments`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `transaction_id` (FK `transactions.id`), `uploaded_by_user_id` (FK `users.id`), `disk` (default `'private'`), `file_path`, `original_name`, `mime_type`, `file_size`, `checksum_sha256`, `revision` (`BIGINT UNSIGNED` default `1`), `created_at`, `updated_at`, `deleted_at`.

### 2.4 Anggaran, Tabungan, Utang, Tagihan, & Transaksi Berulang
15. **`budgets`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `created_by_user_id` (FK `users.id`), `name`, `period_year` (`SMALLINT`), `period_month` (`TINYINT`), `total_amount` (`DECIMAL(18,2)`), `notes`, `revision` (`BIGINT UNSIGNED` default `1`), `created_at`, `updated_at`, `deleted_at`.
    - **Unique**: `UNIQUE (family_id, period_year, period_month)`.
16. **`budget_details`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `budget_id` (FK `budgets.id`), `category_id` (FK `categories.id`), `amount` (`DECIMAL(18,2)`), `alert_threshold_percent` (`TINYINT` default `80`), `revision` (`BIGINT UNSIGNED` default `1`), `created_at`, `updated_at`, `deleted_at`.
    - **Unique**: `UNIQUE (budget_id, category_id)`.
17. **`savings_goals`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `linked_wallet_id` (FK `wallets.id` nullable), `created_by_user_id` (FK `users.id`), `name`, `target_amount` (`DECIMAL(18,2)`), `current_amount` (`DECIMAL(18,2)` default `0.00`), `target_date` (`DATE` nullable), `color`, `icon`, `status` (`active`, `completed`, `cancelled`), `revision` (`BIGINT UNSIGNED` default `1`), `created_at`, `updated_at`, `deleted_at`.
18. **`savings_entries`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `savings_goal_id` (FK `savings_goals.id`), `wallet_id` (FK `wallets.id` nullable), `transaction_id` (FK `transactions.id` nullable), `created_by_user_id` (FK `users.id`), `direction` (`credit`, `debit` — `credit` menambah tabungan, `debit` menarik tabungan), `amount` (`DECIMAL(18,2)`), `entry_date` (`DATETIME`), `notes`, `revision` (`BIGINT UNSIGNED` default `1`), `created_at`, `updated_at`, `deleted_at`.
19. **`debts`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `created_by_user_id` (FK `users.id`), `type` (`payable`, `receivable`), `counterparty_name`, `counterparty_contact`, `principal_amount` (`DECIMAL(18,2)`), `remaining_amount` (`DECIMAL(18,2)`), `start_date` (`DATE`), `due_date` (`DATE` nullable), `status` (`active`, `paid`, `cancelled`), `notes`, `revision` (`BIGINT UNSIGNED` default `1`), `created_at`, `updated_at`, `deleted_at`.
20. **`debt_payments`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `debt_id` (FK `debts.id`), `wallet_id` (FK `wallets.id` nullable), `transaction_id` (FK `transactions.id` nullable), `created_by_user_id` (FK `users.id`), `amount` (`DECIMAL(18,2)`), `payment_date` (`DATETIME`), `notes`, `revision` (`BIGINT UNSIGNED` default `1`), `created_at`, `updated_at`, `deleted_at`.
21. **`bills`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `category_id` (FK `categories.id`), `default_wallet_id` (FK `wallets.id` nullable), `created_by_user_id` (FK `users.id`), `name`, `amount` (`DECIMAL(18,2)`), `due_day` (`TINYINT`), `frequency` (`monthly`, `yearly`, `one_time`), `next_due_date` (`DATE`), `remind_days_before` (`TINYINT` default `3`), `is_active` (`BOOLEAN` default `true`), `revision` (`BIGINT UNSIGNED` default `1`), `created_at`, `updated_at`, `deleted_at`.
22. **`recurring_transactions`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `wallet_id` (FK `wallets.id`), `destination_wallet_id` (FK `wallets.id` nullable), `category_id` (FK `categories.id` nullable), `created_by_user_id` (FK `users.id`), `type` (`income`, `expense`, `transfer`), `visibility` (`shared`, `private`), `amount` (`DECIMAL(18,2)`), `frequency` (`daily`, `weekly`, `monthly`, `yearly`), `next_run_date` (`DATE`), `last_run_at` (`DATETIME` nullable), `description`, `is_active` (`BOOLEAN` default `true`), `revision` (`BIGINT UNSIGNED` default `1`), `created_at`, `updated_at`, `deleted_at`.

### 2.5 Notifikasi, Audit, & Sinkronisasi
23. **`notifications`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id` nullable), `user_id` (FK `users.id`), `type`, `title`, `body`, `data_json`, `read_at`, `created_at`, `updated_at`.
24. **`activity_logs`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id` nullable), `user_id` (FK `users.id` nullable), `device_id` (FK `devices.id` nullable), `action`, `auditable_type`, `auditable_id`, `auditable_uuid`, `old_values_json`, `new_values_json`, `ip_address`, `user_agent`, `created_at`.
25. **`sync_operations`**:
    - `id` (`BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY` — berfungsi sebagai **Monotonic Server Cursor / Revision**), `operation_uuid` (`CHAR(36) UNIQUE`), `family_id` (FK `families.id`), `user_id` (FK `users.id`), `device_id` (FK `devices.id` nullable), `entity_type` (`wallet`, `wallet_entry`, `category`, `transaction`, `budget`, `budget_detail`, `savings_goal`, `savings_entry`, `debt`, `debt_payment`, `bill`, `recurring_transaction`), `entity_uuid` (`CHAR(36)`), `visibility` (`shared`, `private`), `owner_user_id` (FK `users.id` nullable), `action` (`upsert`, `delete`), `entity_revision` (`BIGINT UNSIGNED`), `payload` (`JSON`), `created_at` (`TIMESTAMP`).
    - **Indexes**:
      - `INDEX idx_sync_ops_family_cursor (family_id, id)`
      - `INDEX idx_sync_ops_entity (family_id, entity_type, entity_uuid)`
26. **`sync_cursors`**:
    - `id` (BIGINT PK), `uuid` (CHAR(36) UNIQUE), `family_id` (FK `families.id`), `user_id` (FK `users.id`), `device_id` (FK `devices.id`), `last_acknowledged_cursor` (`BIGINT UNSIGNED` default `0`), `last_pushed_at` (`TIMESTAMP` nullable), `last_pulled_at` (`TIMESTAMP` nullable), `created_at`, `updated_at`.
    - **Unique**: `UNIQUE (family_id, device_id)`.
27. **`idempotency_keys`**:
    - `id` (BIGINT PK), `key_hash` (`CHAR(64) UNIQUE`), `family_id` (FK `families.id` nullable), `user_id` (FK `users.id`), `device_id` (FK `devices.id` nullable), `endpoint` (`VARCHAR(191)`), `request_hash` (`CHAR(64)`), `response_code` (`SMALLINT`), `response_body` (`JSON`), `expires_at` (`TIMESTAMP`), `created_at` (`TIMESTAMP`).
    - **Index**: `INDEX (expires_at)`.
