<?php

declare(strict_types=1);

namespace App\Services;

use App\Enums\SyncAction;
use App\Enums\TransactionVisibility;
use App\Exceptions\BusinessRuleException;
use App\Http\Resources\Api\V1\BudgetResource;
use App\Http\Resources\Api\V1\CategoryResource;
use App\Http\Resources\Api\V1\FamilyMemberResource;
use App\Http\Resources\Api\V1\FamilyResource;
use App\Http\Resources\Api\V1\TransactionResource;
use App\Http\Resources\Api\V1\WalletResource;
use App\Models\Budget;
use App\Models\Category;
use App\Models\Device;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\IdempotencyKey;
use App\Models\SyncCursor;
use App\Models\SyncOperation;
use App\Models\Transaction;
use App\Models\User;
use App\Models\Wallet;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Gate;
use Throwable;

class SyncService
{
    public function __construct(
        private readonly TransactionService $transactionService,
        private readonly WalletService $walletService,
        private readonly CategoryService $categoryService,
        private readonly BudgetService $budgetService,
        private readonly AuditLogService $auditLog
    ) {}

    /**
     * Register or update a device for the authenticated user and initialize its sync_cursors row for the active family.
     *
     * @param  array<string, mixed>  $data
     * @return array<string, mixed>
     */
    public function registerDevice(
        User $user,
        Family $family,
        array $data,
        ?Request $request = null
    ): array {
        return DB::transaction(function () use ($user, $family, $data, $request): array {
            $identifier = trim((string) $data['device_identifier']);
            $platform = strtolower((string) ($data['platform'] ?? 'android'));

            $device = Device::query()->updateOrCreate(
                [
                    'user_id' => $user->id,
                    'device_identifier' => $identifier,
                ],
                [
                    'device_name' => (string) ($data['device_name'] ?? 'Perangkat Mobile'),
                    'platform' => in_array($platform, ['android', 'ios', 'web'], true) ? $platform : 'android',
                    'os_version' => $data['os_version'] ?? null,
                    'app_version' => $data['app_version'] ?? null,
                    'fcm_token' => $data['fcm_token'] ?? null,
                    'last_active_at' => now(),
                    'revoked_at' => null,
                ]
            );

            $syncCursor = SyncCursor::query()->firstOrCreate(
                [
                    'family_id' => $family->id,
                    'device_id' => $device->id,
                ],
                [
                    'user_id' => $user->id,
                    'last_acknowledged_cursor' => 0,
                ]
            );

            $latestCursor = $this->getFamilyLatestCursor($family);

            $this->auditLog->record(
                action: 'sync.device_registered',
                auditable: $device,
                user: $user,
                family: $family,
                newValues: [
                    'device_identifier' => $device->device_identifier,
                    'device_uuid' => $device->uuid,
                ],
                request: $request,
                device: $device
            );

            return [
                'device' => [
                    'id' => $device->id,
                    'uuid' => $device->uuid,
                    'device_identifier' => $device->device_identifier,
                    'device_name' => $device->device_name,
                    'platform' => $device->platform,
                ],
                'cursor' => [
                    'last_acknowledged_cursor' => (int) $syncCursor->last_acknowledged_cursor,
                    'latest_server_cursor' => $latestCursor,
                ],
            ];
        });
    }

    /**
     * Process a batch of offline outbox operations from a device.
     * Each operation is processed inside its own isolated DB transaction (savepoint) so that
     * a conflict or validation failure on one operation NEVER blocks other independent operations in the batch.
     *
     * @param  array<int, array<string, mixed>>  $operations
     * @return array<string, mixed>
     */
    public function pushOperations(
        User $user,
        Family $family,
        FamilyMember $member,
        array $operations,
        ?string $deviceIdentifier = null,
        ?Request $request = null
    ): array {
        $device = $this->resolveOrCreateDevice($user, $family, $deviceIdentifier, $request);
        $results = [];

        foreach ($operations as $op) {
            $results[] = $this->processSinglePushOperation(
                user: $user,
                family: $family,
                member: $member,
                device: $device,
                op: $op,
                request: $request
            );
        }

        SyncCursor::query()->updateOrCreate(
            [
                'family_id' => $family->id,
                'device_id' => $device->id,
            ],
            [
                'user_id' => $user->id,
                'last_pushed_at' => now(),
            ]
        );

        return [
            'results' => $results,
            'latest_server_cursor' => $this->getFamilyLatestCursor($family),
        ];
    }

    /**
     * Pull incremental changes from `sync_operations` since `afterCursor` using monotonic server cursor (`id`).
     * Strictly filters out private records belonging to other family members.
     *
     * @return array<string, mixed>
     */
    public function pullOperations(
        User $user,
        Family $family,
        FamilyMember $member,
        int $afterCursor = 0,
        int $limit = 100,
        ?string $deviceIdentifier = null,
        ?Request $request = null
    ): array {
        $device = $this->resolveOrCreateDevice($user, $family, $deviceIdentifier, $request);
        $clampedLimit = min(max($limit, 1), 500);

        $query = SyncOperation::query()
            ->where('family_id', $family->id)
            ->where('id', '>', $afterCursor)
            ->orderBy('id');

        if (! $member->hasPermission('transaction.view_private')) {
            $query->where(function ($q) use ($user): void {
                $q->where('visibility', TransactionVisibility::SHARED->value)
                    ->orWhere(function ($privateQ) use ($user): void {
                        $privateQ->where('visibility', TransactionVisibility::PRIVATE->value)
                            ->where('owner_user_id', $user->id);
                    });
            });
        }

        $rows = $query->limit($clampedLimit + 1)->get();
        $hasMore = $rows->count() > $clampedLimit;
        $sliced = $rows->take($clampedLimit);

        $items = [];
        $nextCursor = $afterCursor;

        foreach ($sliced as $row) {
            $nextCursor = (int) $row->id;
            $items[] = [
                'cursor' => (int) $row->id,
                'operation_uuid' => $row->operation_uuid,
                'entity_type' => $row->entity_type,
                'entity_uuid' => $row->entity_uuid,
                'visibility' => $row->visibility->value,
                'action' => $row->action->value,
                'entity_revision' => (int) $row->entity_revision,
                'payload' => $row->payload,
                'created_at' => $row->created_at?->toIso8601String(),
            ];
        }

        SyncCursor::query()->updateOrCreate(
            [
                'family_id' => $family->id,
                'device_id' => $device->id,
            ],
            [
                'user_id' => $user->id,
                'last_pulled_at' => now(),
            ]
        );

        return [
            'after_cursor' => $afterCursor,
            'next_cursor' => $nextCursor,
            'latest_server_cursor' => $this->getFamilyLatestCursor($family),
            'has_more' => $hasMore,
            'operations' => $items,
        ];
    }

    /**
     * Acknowledge that a device has successfully applied all pulled operations up to `cursor`.
     *
     * @return array<string, mixed>
     */
    public function acknowledgeCursor(
        User $user,
        Family $family,
        int $acknowledgedCursor,
        ?string $deviceIdentifier = null,
        ?Request $request = null
    ): array {
        $device = $this->resolveOrCreateDevice($user, $family, $deviceIdentifier, $request);
        $latestServerCursor = $this->getFamilyLatestCursor($family);
        $clampedCursor = min(max($acknowledgedCursor, 0), $latestServerCursor);

        $cursorRow = SyncCursor::query()->updateOrCreate(
            [
                'family_id' => $family->id,
                'device_id' => $device->id,
            ],
            [
                'user_id' => $user->id,
                'last_acknowledged_cursor' => $clampedCursor,
                'last_pulled_at' => now(),
            ]
        );

        return [
            'device_uuid' => $device->uuid,
            'device_identifier' => $device->device_identifier,
            'last_acknowledged_cursor' => (int) $cursorRow->last_acknowledged_cursor,
            'latest_server_cursor' => $latestServerCursor,
        ];
    }

    /**
     * Return synchronization health and cursor status for the device and family.
     *
     * @return array<string, mixed>
     */
    public function getStatus(
        User $user,
        Family $family,
        FamilyMember $member,
        ?string $deviceIdentifier = null,
        ?Request $request = null
    ): array {
        $device = $this->resolveOrCreateDevice($user, $family, $deviceIdentifier, $request);
        $cursorRow = SyncCursor::query()
            ->where('family_id', $family->id)
            ->where('device_id', $device->id)
            ->first();

        $lastAck = (int) ($cursorRow?->last_acknowledged_cursor ?? 0);
        $latestServerCursor = $this->getFamilyLatestCursor($family);

        $pendingPullQuery = SyncOperation::query()
            ->where('family_id', $family->id)
            ->where('id', '>', $lastAck);

        if (! $member->hasPermission('transaction.view_private')) {
            $pendingPullQuery->where(function ($q) use ($user): void {
                $q->where('visibility', TransactionVisibility::SHARED->value)
                    ->orWhere(function ($privateQ) use ($user): void {
                        $privateQ->where('visibility', TransactionVisibility::PRIVATE->value)
                            ->where('owner_user_id', $user->id);
                    });
            });
        }

        $pendingPullCount = $pendingPullQuery->count();

        return [
            'family_id' => $family->id,
            'family_uuid' => $family->uuid,
            'device_uuid' => $device->uuid,
            'device_identifier' => $device->device_identifier,
            'last_acknowledged_cursor' => $lastAck,
            'latest_server_cursor' => $latestServerCursor,
            'pending_pull_count' => $pendingPullCount,
            'is_up_to_date' => $pendingPullCount === 0,
            'last_pushed_at' => $cursorRow?->last_pushed_at?->toIso8601String(),
            'last_pulled_at' => $cursorRow?->last_pulled_at?->toIso8601String(),
        ];
    }

    /**
     * Full Bootstrap / Resynchronization Snapshot for a new device or full state recovery.
     *
     * @return array<string, mixed>
     */
    public function getBootstrapSnapshot(
        User $user,
        Family $family,
        FamilyMember $member,
        ?string $deviceIdentifier = null,
        ?Request $request = null
    ): array {
        $device = $this->resolveOrCreateDevice($user, $family, $deviceIdentifier, $request);
        $bootstrapCursor = $this->getFamilyLatestCursor($family);

        $family->load(['owner', 'members.user', 'members.role.permissions']);

        $wallets = Wallet::query()
            ->forFamily($family)
            ->visibleToMember($member)
            ->orderBy('id')
            ->get();

        $categories = Category::query()
            ->forFamily($family)
            ->orderBy('type')
            ->orderBy('sort_order')
            ->orderBy('id')
            ->get();

        $transactions = Transaction::query()
            ->forFamily($family)
            ->visibleToMember($member)
            ->with(['wallet', 'destinationWallet', 'category'])
            ->orderByDesc('transaction_date')
            ->orderByDesc('id')
            ->limit(250)
            ->get();

        $budgets = Budget::query()
            ->forFamily($family)
            ->with(['details.category'])
            ->orderByDesc('period_year')
            ->orderByDesc('period_month')
            ->limit(24)
            ->get();

        SyncCursor::query()->updateOrCreate(
            [
                'family_id' => $family->id,
                'device_id' => $device->id,
            ],
            [
                'user_id' => $user->id,
                'last_acknowledged_cursor' => $bootstrapCursor,
                'last_pulled_at' => now(),
            ]
        );

        return [
            'bootstrap_cursor' => $bootstrapCursor,
            'device_uuid' => $device->uuid,
            'family' => (new FamilyResource($family))->resolve($request),
            'members' => FamilyMemberResource::collection($family->members->where('status', 'active')->values())->resolve($request),
            'wallets' => WalletResource::collection($wallets)->resolve($request),
            'categories' => CategoryResource::collection($categories)->resolve($request),
            'transactions' => TransactionResource::collection($transactions)->resolve($request),
            'budgets' => BudgetResource::collection($budgets)->resolve($request),
        ];
    }

    /**
     * @param  array<string, mixed>  $op
     * @return array<string, mixed>
     */
    private function processSinglePushOperation(
        User $user,
        Family $family,
        FamilyMember $member,
        Device $device,
        array $op,
        ?Request $request = null
    ): array {
        $operationUuid = (string) $op['operation_uuid'];
        $entityType = (string) $op['entity_type'];
        $entityUuid = (string) $op['entity_uuid'];
        $action = (string) $op['action'];
        $baseRevision = (int) ($op['base_revision'] ?? 0);
        $forceOverwrite = (bool) ($op['force_overwrite'] ?? false);
        $payload = is_array($op['payload'] ?? null) ? $op['payload'] : [];

        // 1. Per-operation idempotency check using operation_uuid
        $opKeyHash = hash('sha256', implode('|', [
            'sync_op',
            (string) $family->id,
            $operationUuid,
        ]));

        $existingIdempotency = IdempotencyKey::query()
            ->where('key_hash', $opKeyHash)
            ->first();

        if ($existingIdempotency !== null && is_array($existingIdempotency->response_body)) {
            $replayed = $existingIdempotency->response_body;
            $replayed['idempotent_replay'] = true;

            return $replayed;
        }

        try {
            $result = DB::transaction(function () use (
                $user,
                $family,
                $member,
                $operationUuid,
                $entityType,
                $entityUuid,
                $action,
                $baseRevision,
                $forceOverwrite,
                $payload,
                $request
            ): array {
                if ($entityType === 'transaction') {
                    return $this->applyTransactionSyncOperation(
                        user: $user,
                        family: $family,
                        member: $member,
                        operationUuid: $operationUuid,
                        entityUuid: $entityUuid,
                        action: $action,
                        baseRevision: $baseRevision,
                        forceOverwrite: $forceOverwrite,
                        payload: $payload,
                        request: $request
                    );
                }

                if ($entityType === 'wallet') {
                    return $this->applyWalletSyncOperation(
                        user: $user,
                        family: $family,
                        operationUuid: $operationUuid,
                        entityUuid: $entityUuid,
                        action: $action,
                        baseRevision: $baseRevision,
                        forceOverwrite: $forceOverwrite,
                        payload: $payload,
                        request: $request
                    );
                }

                if ($entityType === 'category') {
                    return $this->applyCategorySyncOperation(
                        user: $user,
                        family: $family,
                        operationUuid: $operationUuid,
                        entityUuid: $entityUuid,
                        action: $action,
                        baseRevision: $baseRevision,
                        forceOverwrite: $forceOverwrite,
                        payload: $payload,
                        request: $request
                    );
                }

                if ($entityType === 'budget') {
                    return $this->applyBudgetSyncOperation(
                        user: $user,
                        family: $family,
                        operationUuid: $operationUuid,
                        entityUuid: $entityUuid,
                        action: $action,
                        baseRevision: $baseRevision,
                        forceOverwrite: $forceOverwrite,
                        payload: $payload,
                        request: $request
                    );
                }

                throw new BusinessRuleException(
                    message: "Tipe entitas sinkronisasi [{$entityType}] tidak didukung.",
                    errorCode: 'UNSUPPORTED_SYNC_ENTITY',
                    statusCode: 422
                );
            });

            if (in_array($result['status'], ['applied', 'conflict'], true)) {
                IdempotencyKey::query()->updateOrCreate(
                    ['key_hash' => $opKeyHash],
                    [
                        'family_id' => $family->id,
                        'user_id' => $user->id,
                        'device_id' => $device->id,
                        'endpoint' => 'POST /api/v1/sync/push#'.$operationUuid,
                        'request_hash' => hash('sha256', json_encode($op) ?: ''),
                        'response_code' => 200,
                        'response_body' => $result,
                        'expires_at' => now()->addDays(7),
                        'created_at' => now(),
                    ]
                );
            }

            return $result;
        } catch (BusinessRuleException $e) {
            return [
                'operation_uuid' => $operationUuid,
                'entity_type' => $entityType,
                'entity_uuid' => $entityUuid,
                'status' => 'rejected',
                'error_code' => $e->getErrorCode(),
                'message' => $e->getMessage(),
            ];
        } catch (Throwable $e) {
            return [
                'operation_uuid' => $operationUuid,
                'entity_type' => $entityType,
                'entity_uuid' => $entityUuid,
                'status' => 'rejected',
                'error_code' => 'OPERATION_FAILED',
                'message' => $e->getMessage() !== '' ? $e->getMessage() : 'Operasi gagal diproses.',
            ];
        }
    }

    /**
     * @param  array<string, mixed>  $payload
     * @return array<string, mixed>
     */
    private function applyTransactionSyncOperation(
        User $user,
        Family $family,
        FamilyMember $member,
        string $operationUuid,
        string $entityUuid,
        string $action,
        int $baseRevision,
        bool $forceOverwrite,
        array $payload,
        ?Request $request = null
    ): array {
        /** @var Transaction|null $existing */
        $existing = Transaction::withTrashed()
            ->where('family_id', $family->id)
            ->where('uuid', $entityUuid)
            ->with(['wallet', 'destinationWallet', 'category'])
            ->first();

        if ($action === SyncAction::UPSERT->value) {
            if ($existing === null) {
                if (! Gate::forUser($user)->allows('create', [Transaction::class, $family])) {
                    throw new BusinessRuleException(
                        message: 'Anda tidak memiliki hak akses untuk membuat transaksi.',
                        errorCode: 'FORBIDDEN',
                        statusCode: 403
                    );
                }

                $created = $this->transactionService->createTransaction(
                    actor: $user,
                    family: $family,
                    actorMembership: $member,
                    data: array_merge($payload, ['uuid' => $entityUuid]),
                    request: $request
                );

                return [
                    'operation_uuid' => $operationUuid,
                    'entity_type' => 'transaction',
                    'entity_uuid' => $created->uuid,
                    'status' => 'applied',
                    'server_revision' => (int) $created->revision,
                    'cursor' => $this->getLatestEntityCursor($family, 'transaction', $created->uuid),
                    'server_record' => (new TransactionResource($created))->resolve($request),
                ];
            }

            if (! Gate::forUser($user)->allows('update', $existing)) {
                throw new BusinessRuleException(
                    message: 'Anda tidak memiliki hak akses untuk mengubah transaksi ini.',
                    errorCode: 'FORBIDDEN',
                    statusCode: 403
                );
            }

            // Explicit conflict detection: never blindly overwrite if server is ahead or record was deleted
            if (! $forceOverwrite && ($existing->trashed() || $baseRevision < (int) $existing->revision)) {
                return [
                    'operation_uuid' => $operationUuid,
                    'entity_type' => 'transaction',
                    'entity_uuid' => $existing->uuid,
                    'status' => 'conflict',
                    'conflict_reason' => $existing->trashed()
                        ? 'Transaksi telah dihapus di perangkat lain.'
                        : 'Transaksi telah diubah di perangkat lain dengan revisi lebih baru.',
                    'base_revision' => $baseRevision,
                    'server_revision' => (int) $existing->revision,
                    'server_record' => (new TransactionResource($existing))->resolve($request),
                ];
            }

            if ($existing->trashed() && $forceOverwrite) {
                $existing = $this->transactionService->restoreTransaction($user, $family, $existing, $request);
            }

            $updated = $this->transactionService->updateTransaction(
                actor: $user,
                family: $family,
                actorMembership: $member,
                transaction: $existing,
                data: $payload,
                request: $request
            );

            return [
                'operation_uuid' => $operationUuid,
                'entity_type' => 'transaction',
                'entity_uuid' => $updated->uuid,
                'status' => 'applied',
                'server_revision' => (int) $updated->revision,
                'cursor' => $this->getLatestEntityCursor($family, 'transaction', $updated->uuid),
                'server_record' => (new TransactionResource($updated))->resolve($request),
            ];
        }

        // Action == 'delete'
        if ($existing === null || $existing->trashed()) {
            return [
                'operation_uuid' => $operationUuid,
                'entity_type' => 'transaction',
                'entity_uuid' => $entityUuid,
                'status' => 'applied',
                'server_revision' => (int) ($existing?->revision ?? 1),
                'cursor' => $this->getFamilyLatestCursor($family),
            ];
        }

        if (! Gate::forUser($user)->allows('delete', $existing)) {
            throw new BusinessRuleException(
                message: 'Anda tidak memiliki hak akses untuk menghapus transaksi ini.',
                errorCode: 'FORBIDDEN',
                statusCode: 403
            );
        }

        if (! $forceOverwrite && $baseRevision > 0 && $baseRevision < (int) $existing->revision) {
            return [
                'operation_uuid' => $operationUuid,
                'entity_type' => 'transaction',
                'entity_uuid' => $existing->uuid,
                'status' => 'conflict',
                'conflict_reason' => 'Transaksi telah diubah di perangkat lain sebelum penghapusan diterapkan.',
                'base_revision' => $baseRevision,
                'server_revision' => (int) $existing->revision,
                'server_record' => (new TransactionResource($existing))->resolve($request),
            ];
        }

        $this->transactionService->deleteTransaction($user, $family, $existing, $request);

        return [
            'operation_uuid' => $operationUuid,
            'entity_type' => 'transaction',
            'entity_uuid' => $entityUuid,
            'status' => 'applied',
            'server_revision' => (int) $existing->fresh()->revision,
            'cursor' => $this->getLatestEntityCursor($family, 'transaction', $entityUuid),
        ];
    }

    /**
     * @param  array<string, mixed>  $payload
     * @return array<string, mixed>
     */
    private function applyWalletSyncOperation(
        User $user,
        Family $family,
        string $operationUuid,
        string $entityUuid,
        string $action,
        int $baseRevision,
        bool $forceOverwrite,
        array $payload,
        ?Request $request = null
    ): array {
        /** @var Wallet|null $existing */
        $existing = Wallet::withTrashed()
            ->where('family_id', $family->id)
            ->where('uuid', $entityUuid)
            ->first();

        if ($action === SyncAction::UPSERT->value) {
            if ($existing === null) {
                if (! Gate::forUser($user)->allows('create', [Wallet::class, $family])) {
                    throw new BusinessRuleException(
                        message: 'Anda tidak memiliki hak akses untuk membuat rekening.',
                        errorCode: 'FORBIDDEN',
                        statusCode: 403
                    );
                }

                $created = $this->walletService->createWallet(
                    actor: $user,
                    family: $family,
                    data: array_merge($payload, ['uuid' => $entityUuid]),
                    request: $request
                );

                return [
                    'operation_uuid' => $operationUuid,
                    'entity_type' => 'wallet',
                    'entity_uuid' => $created->uuid,
                    'status' => 'applied',
                    'server_revision' => (int) $created->revision,
                    'cursor' => $this->getFamilyLatestCursor($family),
                    'server_record' => (new WalletResource($created))->resolve($request),
                ];
            }

            if (! Gate::forUser($user)->allows('update', $existing)) {
                throw new BusinessRuleException(
                    message: 'Anda tidak memiliki hak akses untuk mengubah rekening.',
                    errorCode: 'FORBIDDEN',
                    statusCode: 403
                );
            }

            if (! $forceOverwrite && ($existing->trashed() || $baseRevision < (int) $existing->revision)) {
                return [
                    'operation_uuid' => $operationUuid,
                    'entity_type' => 'wallet',
                    'entity_uuid' => $existing->uuid,
                    'status' => 'conflict',
                    'conflict_reason' => 'Rekening telah diubah di perangkat lain.',
                    'base_revision' => $baseRevision,
                    'server_revision' => (int) $existing->revision,
                    'server_record' => (new WalletResource($existing))->resolve($request),
                ];
            }

            $updated = $this->walletService->updateWallet($user, $existing, $payload, $request);

            return [
                'operation_uuid' => $operationUuid,
                'entity_type' => 'wallet',
                'entity_uuid' => $updated->uuid,
                'status' => 'applied',
                'server_revision' => (int) $updated->revision,
                'cursor' => $this->getFamilyLatestCursor($family),
                'server_record' => (new WalletResource($updated))->resolve($request),
            ];
        }

        if ($existing !== null && ! $existing->trashed()) {
            $this->walletService->deleteWallet($user, $existing, $request);
        }

        return [
            'operation_uuid' => $operationUuid,
            'entity_type' => 'wallet',
            'entity_uuid' => $entityUuid,
            'status' => 'applied',
            'server_revision' => (int) ($existing?->revision ?? 1),
            'cursor' => $this->getFamilyLatestCursor($family),
        ];
    }

    /**
     * @param  array<string, mixed>  $payload
     * @return array<string, mixed>
     */
    private function applyCategorySyncOperation(
        User $user,
        Family $family,
        string $operationUuid,
        string $entityUuid,
        string $action,
        int $baseRevision,
        bool $forceOverwrite,
        array $payload,
        ?Request $request = null
    ): array {
        /** @var Category|null $existing */
        $existing = Category::withTrashed()
            ->where('family_id', $family->id)
            ->where('uuid', $entityUuid)
            ->first();

        if ($action === SyncAction::UPSERT->value) {
            if ($existing === null) {
                $created = $this->categoryService->createCategory(
                    actor: $user,
                    family: $family,
                    data: array_merge($payload, ['uuid' => $entityUuid]),
                    request: $request
                );

                return [
                    'operation_uuid' => $operationUuid,
                    'entity_type' => 'category',
                    'entity_uuid' => $created->uuid,
                    'status' => 'applied',
                    'server_revision' => (int) $created->revision,
                    'cursor' => $this->getFamilyLatestCursor($family),
                    'server_record' => (new CategoryResource($created))->resolve($request),
                ];
            }

            if (! $forceOverwrite && $baseRevision < (int) $existing->revision) {
                return [
                    'operation_uuid' => $operationUuid,
                    'entity_type' => 'category',
                    'entity_uuid' => $existing->uuid,
                    'status' => 'conflict',
                    'base_revision' => $baseRevision,
                    'server_revision' => (int) $existing->revision,
                    'server_record' => (new CategoryResource($existing))->resolve($request),
                ];
            }

            $updated = $this->categoryService->updateCategory($user, $family, $existing, $payload, $request);

            return [
                'operation_uuid' => $operationUuid,
                'entity_type' => 'category',
                'entity_uuid' => $updated->uuid,
                'status' => 'applied',
                'server_revision' => (int) $updated->revision,
                'cursor' => $this->getFamilyLatestCursor($family),
                'server_record' => (new CategoryResource($updated))->resolve($request),
            ];
        }

        if ($existing !== null && ! $existing->trashed()) {
            $this->categoryService->deleteCategory($user, $family, $existing, $request);
        }

        return [
            'operation_uuid' => $operationUuid,
            'entity_type' => 'category',
            'entity_uuid' => $entityUuid,
            'status' => 'applied',
            'server_revision' => (int) ($existing?->revision ?? 1),
            'cursor' => $this->getFamilyLatestCursor($family),
        ];
    }

    /**
     * @param  array<string, mixed>  $payload
     * @return array<string, mixed>
     */
    private function applyBudgetSyncOperation(
        User $user,
        Family $family,
        string $operationUuid,
        string $entityUuid,
        string $action,
        int $baseRevision,
        bool $forceOverwrite,
        array $payload,
        ?Request $request = null
    ): array {
        /** @var Budget|null $existing */
        $existing = Budget::withTrashed()
            ->where('family_id', $family->id)
            ->where('uuid', $entityUuid)
            ->with('details.category')
            ->first();

        if ($action === SyncAction::UPSERT->value) {
            if ($existing === null) {
                $created = $this->budgetService->createBudget(
                    actor: $user,
                    family: $family,
                    data: array_merge($payload, ['uuid' => $entityUuid]),
                    request: $request
                );

                return [
                    'operation_uuid' => $operationUuid,
                    'entity_type' => 'budget',
                    'entity_uuid' => $created->uuid,
                    'status' => 'applied',
                    'server_revision' => (int) $created->revision,
                    'cursor' => $this->getLatestEntityCursor($family, 'budget', $created->uuid),
                    'server_record' => (new BudgetResource($created))->resolve($request),
                ];
            }

            if (! $forceOverwrite && $baseRevision < (int) $existing->revision) {
                return [
                    'operation_uuid' => $operationUuid,
                    'entity_type' => 'budget',
                    'entity_uuid' => $existing->uuid,
                    'status' => 'conflict',
                    'base_revision' => $baseRevision,
                    'server_revision' => (int) $existing->revision,
                    'server_record' => (new BudgetResource($existing))->resolve($request),
                ];
            }

            $updated = $this->budgetService->updateBudget($user, $family, $existing, $payload, $request);

            return [
                'operation_uuid' => $operationUuid,
                'entity_type' => 'budget',
                'entity_uuid' => $updated->uuid,
                'status' => 'applied',
                'server_revision' => (int) $updated->revision,
                'cursor' => $this->getLatestEntityCursor($family, 'budget', $updated->uuid),
                'server_record' => (new BudgetResource($updated))->resolve($request),
            ];
        }

        if ($existing !== null && ! $existing->trashed()) {
            $this->budgetService->deleteBudget($user, $family, $existing, $request);
        }

        return [
            'operation_uuid' => $operationUuid,
            'entity_type' => 'budget',
            'entity_uuid' => $entityUuid,
            'status' => 'applied',
            'server_revision' => (int) ($existing?->revision ?? 1),
            'cursor' => $this->getLatestEntityCursor($family, 'budget', $entityUuid),
        ];
    }

    private function resolveOrCreateDevice(
        User $user,
        Family $family,
        ?string $deviceIdentifier = null,
        ?Request $request = null
    ): Device {
        $identifier = $deviceIdentifier
            ?? $request?->header('X-Device-ID')
            ?? $request?->header('X-Device-UUID')
            ?? 'default-sync-device';

        $device = Device::query()
            ->where('user_id', $user->id)
            ->where(function ($q) use ($identifier): void {
                $q->where('device_identifier', $identifier)
                    ->orWhere('uuid', $identifier);
            })
            ->first();

        if ($device === null) {
            $device = Device::query()->create([
                'user_id' => $user->id,
                'device_identifier' => (string) $identifier,
                'device_name' => 'Perangkat Sinkronisasi',
                'platform' => 'android',
                'last_active_at' => now(),
            ]);
        } else {
            $device->forceFill(['last_active_at' => now()])->save();
        }

        SyncCursor::query()->firstOrCreate(
            [
                'family_id' => $family->id,
                'device_id' => $device->id,
            ],
            [
                'user_id' => $user->id,
                'last_acknowledged_cursor' => 0,
            ]
        );

        return $device;
    }

    private function getFamilyLatestCursor(Family $family): int
    {
        return (int) (SyncOperation::query()->where('family_id', $family->id)->max('id') ?? 0);
    }

    private function getLatestEntityCursor(Family $family, string $entityType, string $entityUuid): int
    {
        return (int) (SyncOperation::query()
            ->where('family_id', $family->id)
            ->where('entity_type', $entityType)
            ->where('entity_uuid', $entityUuid)
            ->max('id') ?? $this->getFamilyLatestCursor($family));
    }
}
