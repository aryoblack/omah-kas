# Arsitektur Sistem — Family Finance

## 1. Gaya Arsitektur

**Family Finance** dirancang dengan kombinasi:
1. **Modular Monolith Backend (Laravel REST API `/api/v1`)**: Menggunakan pemisahan tegas antara *Controller*, *Form Request*, *Policy*, *Action/Service*, *Repository*, *API Resource*, dan *Immutable Financial Ledger*.
2. **Feature-Based Clean Architecture Mobile (Flutter)**: Memisahkan setiap fitur ke dalam tiga lapisan (`data/`, `domain/`, `presentation/`) dengan ketergantungan satu arah menuju lapisan `domain`.
3. **Offline-First & Hybrid Cloud Synchronization**: SQLite lokal (**Drift**) bertindak sebagai sumber data langsung (*Single Source of Truth* untuk UI mobile), sementara MySQL Server bertindak sebagai buku besar otoritatif (*Authoritative Ledger*) bagi seluruh anggota keluarga.

```mermaid
flowchart TB
    subgraph FlutterApp["Mobile App — Flutter (Feature-Based Clean Architecture)"]
        Presentation["Presentation Layer\n(Screens, Widgets, Riverpod Notifiers)"]
        Domain["Domain Layer\n(Entities, UseCases, Repository Interfaces)"]
        Data["Data Layer\n(Repository Implementations, Models)"]
        LocalDS["Local Datasource\n(Drift SQLite & Sync Queue)"]
        RemoteDS["Remote Datasource\n(Dio API Client & Interceptors)"]
        SyncMgr["Sync Manager\n(Push, Pull, Acknowledge, Bootstrap, Conflict Handler)"]

        Presentation --> Domain
        Domain --> Data
        Data --> LocalDS
        Data --> RemoteDS
        SyncMgr --> LocalDS
        SyncMgr --> RemoteDS
    end

    subgraph LaravelBackend["Backend — Laravel REST API (/api/v1)"]
        Middleware["Sanctum Auth, Family Scope, & Idempotency Middleware"]
        Controller["Thin API V1 Controllers"]
        RequestPolicy["Form Requests & Laravel Policies (RBAC)"]
        ActionService["Services & Atomic Financial Actions (BCMath)"]
        LedgerEngine["Financial Ledger Engine (wallet_entries & Reversals)"]
        MySQL[("MySQL 8.0\n(27 Authoritative Tables)")]

        Middleware --> Controller
        Controller --> RequestPolicy
        Controller --> ActionService
        ActionService --> LedgerEngine
        LedgerEngine --> MySQL
    end

    RemoteDS <-->|"HTTPS JSON /api/v1"| Middleware
```

---

## 2. Arsitektur Backend (`backend/`)

### 2.1 Struktur Direktori Modular Laravel
```text
backend/
├── app/
│   ├── Actions/
│   │   ├── Auth/
│   │   ├── Family/
│   │   ├── Ledger/
│   │   │   ├── RecordIncomeEntryAction.php
│   │   │   ├── RecordExpenseEntryAction.php
│   │   │   ├── ExecuteTransferEntriesAction.php
│   │   │   ├── ReverseTransactionEntriesAction.php
│   │   │   └── ReconcileWalletBalanceAction.php
│   │   └── Sync/
│   │       ├── ProcessSyncPushAction.php
│   │       ├── FetchSyncPullAction.php
│   │       ├── AcknowledgeSyncCursorAction.php
│   │       └── GenerateSyncBootstrapAction.php
│   ├── DTOs/
│   ├── Enums/
│   ├── Events/
│   ├── Http/
│   │   ├── Controllers/Api/V1/
│   │   ├── Middleware/
│   │   │   ├── ResolveFamilyContext.php
│   │   │   └── VerifyIdempotencyKey.php
│   │   ├── Requests/Api/V1/
│   │   └── Resources/Api/V1/
│   ├── Jobs/
│   ├── Listeners/
│   ├── Models/
│   ├── Notifications/
│   ├── Policies/
│   ├── Repositories/
│   └── Services/
│       ├── FinancialMathService.php
│       ├── LedgerService.php
│       ├── BudgetService.php
│       ├── ReportService.php
│       ├── ReportExportService.php
│       ├── SyncService.php
│       └── AuditLogService.php
├── database/
│   ├── migrations/
│   ├── factories/
│   └── seeders/
├── routes/
│   └── api.php
└── tests/
    ├── Feature/Api/V1/
    └── Unit/
```

### 2.2 Keputusan Arsitektur Backend
1. **Buku Besar Mutasi (`LedgerService` & `wallet_entries`)**:
   - Tidak ada satu pun kode yang diizinkan melakukan `$wallet->update(['cached_balance' => ...])` di luar `LedgerService`.
   - Setiap transaksi terkunci dengan `Wallet::whereIn('id', $walletIds)->orderBy('id')->lockForUpdate()->get()` (diurutkan berdasarkan `id` untuk mencegah *deadlock* pada transfer silang).
   - Koreksi transaksi selalu menjalankan `ReverseTransactionEntriesAction` terlebih dahulu sebelum menulis entri baru.
2. **Idempotency Barrier (`idempotency_keys`)**:
   - Middleware/Service memeriksa `X-Idempotency-Key` atau `operation_uuid` sebelum mengeksekusi transaksi database. Jika kunci sudah ada untuk pengguna dan keluarga tersebut, respons sebelumnya dikembalikan tanpa mengeksekusi ulang mutasi ledger.

---

## 3. Arsitektur Mobile (`mobile/`)

### 3.1 Struktur Direktori Feature-Based Clean Architecture
```text
mobile/
├── lib/
│   ├── main.dart
│   ├── app.dart
│   ├── core/
│   │   ├── config/
│   │   ├── constants/
│   │   ├── database/          # Drift AppDatabase, Tables, DAOs
│   │   ├── errors/            # Failure, AppException, ErrorHandler
│   │   ├── network/           # Dio ApiClient, AuthInterceptor, FamilyContextInterceptor
│   │   ├── router/            # GoRouter configuration & shell navigation
│   │   ├── security/          # SecureStorageService, BiometricAuthService, PinGuard
│   │   ├── sync/              # SyncManager, SyncQueueProcessor, ConflictResolver
│   │   ├── theme/             # AppTheme, AppColors, AppTypography, AppSpacing
│   │   └── utils/             # CurrencyFormatter, DateFormatter, MoneyMath
│   ├── features/
│   │   ├── auth/
│   │   │   ├── data/          # models, datasources (local/remote), repositories
│   │   │   ├── domain/        # entities, repositories, usecases
│   │   │   └── presentation/  # providers, screens, widgets
│   │   ├── family/
│   │   ├── dashboard/
│   │   ├── wallets/
│   │   ├── categories/
│   │   ├── transactions/
│   │   ├── budgets/
│   │   ├── savings/
│   │   ├── debts/
│   │   ├── bills/
│   │   ├── reports/
│   │   ├── notifications/
│   │   └── settings/
│   └── shared/
│       ├── widgets/           # Komponen UI fintech reusable
│       ├── models/
│       └── enums/
└── test/
```

### 3.2 Sistem Desain UI/UX (Fintech Design System)
- **Palet Warna Resmi**:
  - Primary: `#16A34A`
  - Secondary: `#0D9488`
  - Background: `#F8FAFC` (Light) / `#0B1120` (Dark)
  - Surface: `#FFFFFF` (Light) / `#1E293B` (Dark)
  - Income: `#16A34A`
  - Expense: `#DC2626`
  - Warning: `#F59E0B`
  - Text Primary: `#0F172A` (Light) / `#F8FAFC` (Dark)
  - Text Secondary: `#64748B` (Light) / `#94A3B8` (Dark)
- **Tipografi**: `Inter` dengan *tabular figures* untuk kesejajaran angka nominal Rupiah.
- **Border Radius**: `12px` hingga `20px`.
- **Bottom Navigation (5 Menu Utama)**:
  1. `Home` (Dashboard)
  2. `Transaksi` (Daftar & Filter Transaksi)
  3. `Tambah` (Aksi Cepat Tambah Transaksi dalam beberapa langkah singkat)
  4. `Laporan` (Grafik Arus Kas, Kategori, & Ekspor PDF/Excel)
  5. `Keluarga` (Anggota, Undangan, Hak Akses, & Perpindahan Keluarga)
