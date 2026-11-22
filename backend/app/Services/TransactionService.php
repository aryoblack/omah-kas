<?php

declare(strict_types=1);

namespace App\Services;

use App\Enums\SyncAction;
use App\Enums\TransactionType;
use App\Enums\TransactionVisibility;
use App\Exceptions\BusinessRuleException;
use App\Models\Category;
use App\Models\Device;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\SyncOperation;
use App\Models\Transaction;
use App\Models\TransactionAttachment;
use App\Models\User;
use App\Models\Wallet;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Http\Request;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

class TransactionService
{
    public function __construct(
        private readonly FinancialMathService $math,
        private readonly LedgerService $ledgerService,
        private readonly AuditLogService $auditLog
    ) {}

    /**
     * @param  array<string, mixed>  $filters
     */
    public function paginateForFamily(
        Family $family,
        FamilyMember $member,
        array $filters = [],
        int $perPage = 20
    ): LengthAwarePaginator {
        $query = Transaction::query()
            ->forFamily($family)
            ->visibleToMember($member)
            ->with(['wallet', 'destinationWallet', 'category', 'createdBy', 'owner', 'attachments']);

        if (! empty($filters['include_trashed'])) {
            $query->withTrashed();
        }

        if (! empty($filters['type'])) {
            $query->where('type', (string) $filters['type']);
        }

        if (! empty($filters['visibility'])) {
            $query->where('visibility', (string) $filters['visibility']);
        }

        if (! empty($filters['wallet_id'])) {
            $wallet = $this->resolveWalletInFamily($family, $filters['wallet_id']);
            $query->where(function ($q) use ($wallet): void {
                $q->where('wallet_id', $wallet->id)
                    ->orWhere('destination_wallet_id', $wallet->id);
            });
        }

        if (! empty($filters['category_id'])) {
            $category = $this->resolveCategoryInFamily($family, $filters['category_id']);
            $query->where('category_id', $category->id);
        }

        if (! empty($filters['date_from'])) {
            $query->where('transaction_date', '>=', (string) $filters['date_from']);
        }

        if (! empty($filters['date_to'])) {
            $query->where('transaction_date', '<=', (string) $filters['date_to']);
        }

        if (! empty($filters['search']) && trim((string) $filters['search']) !== '') {
            $search = trim((string) $filters['search']);
            $query->where(function ($q) use ($search): void {
                $q->where('description', 'like', "%{$search}%")
                    ->orWhere('notes', 'like', "%{$search}%")
                    ->orWhere('reference_number', 'like', "%{$search}%");
            });
        }

        return $query
            ->orderByDesc('transaction_date')
            ->orderByDesc('id')
            ->paginate($perPage);
    }

    public function findByIdentifierOrFail(string|int $identifier, ?Family $family = null, bool $withTrashed = false): Transaction
    {
        $query = $withTrashed ? Transaction::withTrashed() : Transaction::query();
        $query->with([
            'family',
            'wallet',
            'destinationWallet',
            'category',
            'createdBy',
            'owner',
            'walletEntries.createdBy',
            'attachments',
        ]);

        if ($family !== null) {
            $query->where('family_id', $family->id);
        }

        if (is_numeric($identifier) && ctype_digit((string) $identifier)) {
            $transaction = $query->where('id', (int) $identifier)->first();
        } else {
            $transaction = $query->where('uuid', (string) $identifier)->first();
        }

        if ($transaction === null) {
            throw new BusinessRuleException(
                message: 'Transaksi tidak ditemukan.',
                errorCode: 'TRANSACTION_NOT_FOUND',
                statusCode: 404
            );
        }

        return $transaction;
    }

    /**
     * Create an Income, Expense, or Transfer transaction atomically with its immutable ledger entries.
     *
     * @param  array<string, mixed>  $data
     */
    public function createTransaction(
        User $actor,
        Family $family,
        FamilyMember $actorMembership,
        array $data,
        ?Request $request = null
    ): Transaction {
        $type = TransactionType::from((string) $data['type']);
        $amount = $this->math->assertPositive((string) $data['amount']);
        $visibility = (string) ($data['visibility'] ?? TransactionVisibility::SHARED->value);

        $walletIdentifier = $data['wallet_id'] ?? $data['wallet_uuid'] ?? $data['source_wallet_id'] ?? null;
        if ($walletIdentifier === null) {
            throw new BusinessRuleException(
                message: 'Rekening sumber atau tujuan wajib dipilih.',
                errorCode: 'WALLET_REQUIRED',
                statusCode: 422
            );
        }

        $wallet = $this->resolveWalletInFamily($family, $walletIdentifier);
        $this->assertMemberCanUseWallet($actorMembership, $wallet);

        $destinationWallet = null;
        $category = null;

        if ($type === TransactionType::TRANSFER) {
            $destIdentifier = $data['destination_wallet_id'] ?? $data['destination_wallet_uuid'] ?? null;
            if ($destIdentifier === null) {
                throw new BusinessRuleException(
                    message: 'Rekening tujuan wajib dipilih untuk transaksi transfer.',
                    errorCode: 'DESTINATION_WALLET_REQUIRED',
                    statusCode: 422
                );
            }

            $destinationWallet = $this->resolveWalletInFamily($family, $destIdentifier);
            $this->assertMemberCanUseWallet($actorMembership, $destinationWallet);

            if ($wallet->id === $destinationWallet->id) {
                throw new BusinessRuleException(
                    message: 'Rekening asal dan rekening tujuan transfer tidak boleh sama.',
                    errorCode: 'SAME_TRANSFER_WALLET',
                    statusCode: 422
                );
            }
        } else {
            $catIdentifier = $data['category_id'] ?? $data['category_uuid'] ?? null;
            if ($catIdentifier === null) {
                throw new BusinessRuleException(
                    message: 'Kategori transaksi wajib dipilih untuk pemasukan dan pengeluaran.',
                    errorCode: 'CATEGORY_REQUIRED',
                    statusCode: 422
                );
            }

            $category = $this->resolveCategoryInFamily($family, $catIdentifier);

            if ($category->type->value !== $type->value) {
                throw new BusinessRuleException(
                    message: "Tipe kategori [{$category->type->value}] tidak sesuai dengan tipe transaksi [{$type->value}].",
                    errorCode: 'CATEGORY_TYPE_MISMATCH',
                    statusCode: 422
                );
            }
        }

        $ownerUserId = $actor->id;
        if (! empty($data['owner_user_id'])) {
            $candidateOwnerId = (int) $data['owner_user_id'];
            $isMember = FamilyMember::query()
                ->where('family_id', $family->id)
                ->where('user_id', $candidateOwnerId)
                ->where('status', 'active')
                ->exists();

            if (! $isMember) {
                throw new BusinessRuleException(
                    message: 'Pemilik transaksi harus merupakan anggota aktif keluarga ini.',
                    errorCode: 'INVALID_TRANSACTION_OWNER',
                    statusCode: 422
                );
            }
            $ownerUserId = $candidateOwnerId;
        }

        return DB::transaction(function () use (
            $actor,
            $family,
            $type,
            $visibility,
            $amount,
            $wallet,
            $destinationWallet,
            $category,
            $ownerUserId,
            $data,
            $request
        ): Transaction {
            $walletIdsToLock = array_filter([$wallet->id, $destinationWallet?->id]);
            $this->ledgerService->lockWalletsInOrder($walletIdsToLock);

            $transaction = Transaction::query()->create([
                'uuid' => $data['uuid'] ?? null,
                'family_id' => $family->id,
                'wallet_id' => $wallet->id,
                'destination_wallet_id' => $destinationWallet?->id,
                'category_id' => $category?->id,
                'created_by_user_id' => $actor->id,
                'owner_user_id' => $ownerUserId,
                'type' => $type->value,
                'visibility' => $visibility,
                'amount' => $amount,
                'transaction_date' => $data['transaction_date'] ?? now(),
                'description' => $data['description'] ?? null,
                'notes' => $data['notes'] ?? null,
                'reference_number' => $data['reference_number'] ?? null,
                'revision' => 1,
            ]);

            $this->ledgerService->applyTransactionEntries($transaction, $actor);

            $this->recordSyncOperation($transaction, $actor, SyncAction::UPSERT, $request);

            $this->auditLog->record(
                action: 'transaction.created',
                auditable: $transaction,
                user: $actor,
                family: $family,
                newValues: [
                    'uuid' => $transaction->uuid,
                    'type' => $transaction->type->value,
                    'visibility' => $transaction->visibility->value,
                    'amount' => (string) $transaction->amount,
                    'wallet_id' => $transaction->wallet_id,
                    'destination_wallet_id' => $transaction->destination_wallet_id,
                    'category_id' => $transaction->category_id,
                ],
                request: $request
            );

            return $transaction->load([
                'wallet',
                'destinationWallet',
                'category',
                'createdBy',
                'owner',
                'walletEntries.createdBy',
                'attachments',
            ]);
        });
    }

    /**
     * Edit/correct an existing transaction atomically:
     * 1. Lock all involved old & new wallets in ascending ID order.
     * 2. Write immutable reversal entries for all active ledger entries of the old state.
     * 3. Update transaction attributes and increment revision.
     * 4. Write new replacement ledger entries and reconcile balances.
     *
     * @param  array<string, mixed>  $data
     */
    public function updateTransaction(
        User $actor,
        Family $family,
        FamilyMember $actorMembership,
        Transaction $transaction,
        array $data,
        ?Request $request = null
    ): Transaction {
        $newType = isset($data['type'])
            ? TransactionType::from((string) $data['type'])
            : $transaction->type;

        $newAmount = isset($data['amount'])
            ? $this->math->assertPositive((string) $data['amount'])
            : $this->math->assertPositive((string) $transaction->amount);

        $newVisibility = (string) ($data['visibility'] ?? $transaction->visibility->value);

        $walletIdentifier = $data['wallet_id'] ?? $data['wallet_uuid'] ?? $transaction->wallet_id;
        $newWallet = $this->resolveWalletInFamily($family, $walletIdentifier);
        $this->assertMemberCanUseWallet($actorMembership, $newWallet);

        $newDestinationWallet = null;
        $newCategory = null;

        if ($newType === TransactionType::TRANSFER) {
            $destIdentifier = $data['destination_wallet_id']
                ?? $data['destination_wallet_uuid']
                ?? $transaction->destination_wallet_id;

            if ($destIdentifier === null) {
                throw new BusinessRuleException(
                    message: 'Rekening tujuan wajib dipilih untuk transaksi transfer.',
                    errorCode: 'DESTINATION_WALLET_REQUIRED',
                    statusCode: 422
                );
            }

            $newDestinationWallet = $this->resolveWalletInFamily($family, $destIdentifier);
            $this->assertMemberCanUseWallet($actorMembership, $newDestinationWallet);

            if ($newWallet->id === $newDestinationWallet->id) {
                throw new BusinessRuleException(
                    message: 'Rekening asal dan rekening tujuan transfer tidak boleh sama.',
                    errorCode: 'SAME_TRANSFER_WALLET',
                    statusCode: 422
                );
            }
        } else {
            $catIdentifier = $data['category_id']
                ?? $data['category_uuid']
                ?? $transaction->category_id;

            if ($catIdentifier === null) {
                throw new BusinessRuleException(
                    message: 'Kategori transaksi wajib dipilih untuk pemasukan dan pengeluaran.',
                    errorCode: 'CATEGORY_REQUIRED',
                    statusCode: 422
                );
            }

            $newCategory = $this->resolveCategoryInFamily($family, $catIdentifier);

            if ($newCategory->type->value !== $newType->value) {
                throw new BusinessRuleException(
                    message: "Tipe kategori [{$newCategory->type->value}] tidak sesuai dengan tipe transaksi [{$newType->value}].",
                    errorCode: 'CATEGORY_TYPE_MISMATCH',
                    statusCode: 422
                );
            }
        }

        return DB::transaction(function () use (
            $actor,
            $family,
            $transaction,
            $newType,
            $newVisibility,
            $newAmount,
            $newWallet,
            $newDestinationWallet,
            $newCategory,
            $data,
            $request
        ): Transaction {
            /** @var Transaction $lockedTx */
            $lockedTx = Transaction::query()->whereKey($transaction->id)->lockForUpdate()->firstOrFail();

            $allInvolvedWalletIds = array_filter([
                (int) $lockedTx->wallet_id,
                $lockedTx->destination_wallet_id !== null ? (int) $lockedTx->destination_wallet_id : null,
                $newWallet->id,
                $newDestinationWallet?->id,
            ]);
            $this->ledgerService->lockWalletsInOrder($allInvolvedWalletIds);

            $oldValues = [
                'type' => $lockedTx->type->value,
                'visibility' => $lockedTx->visibility->value,
                'amount' => (string) $lockedTx->amount,
                'wallet_id' => $lockedTx->wallet_id,
                'destination_wallet_id' => $lockedTx->destination_wallet_id,
                'category_id' => $lockedTx->category_id,
                'description' => $lockedTx->description,
            ];

            // 1. Reverse previous active ledger entries
            $this->ledgerService->reverseActiveTransactionEntries(
                transaction: $lockedTx,
                actor: $actor,
                reason: 'Koreksi transaksi'
            );

            // 2. Apply updated attributes to the transaction
            $lockedTx->wallet_id = $newWallet->id;
            $lockedTx->destination_wallet_id = $newDestinationWallet?->id;
            $lockedTx->category_id = $newCategory?->id;
            $lockedTx->type = $newType;
            $lockedTx->visibility = TransactionVisibility::from($newVisibility);
            $lockedTx->amount = $newAmount;

            if (isset($data['transaction_date'])) {
                $lockedTx->transaction_date = $data['transaction_date'];
            }
            if (array_key_exists('description', $data)) {
                $lockedTx->description = $data['description'];
            }
            if (array_key_exists('notes', $data)) {
                $lockedTx->notes = $data['notes'];
            }
            if (array_key_exists('reference_number', $data)) {
                $lockedTx->reference_number = $data['reference_number'];
            }

            $lockedTx->revision = $lockedTx->revision + 1;
            $lockedTx->save();

            // 3. Record replacement ledger entries
            $this->ledgerService->applyTransactionEntries($lockedTx, $actor);

            $this->recordSyncOperation($lockedTx, $actor, SyncAction::UPSERT, $request);

            $this->auditLog->record(
                action: 'transaction.updated',
                auditable: $lockedTx,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                newValues: [
                    'type' => $lockedTx->type->value,
                    'visibility' => $lockedTx->visibility->value,
                    'amount' => (string) $lockedTx->amount,
                    'wallet_id' => $lockedTx->wallet_id,
                    'destination_wallet_id' => $lockedTx->destination_wallet_id,
                    'category_id' => $lockedTx->category_id,
                    'description' => $lockedTx->description,
                ],
                request: $request
            );

            return $lockedTx->fresh([
                'wallet',
                'destinationWallet',
                'category',
                'createdBy',
                'owner',
                'walletEntries.createdBy',
                'attachments',
            ]);
        });
    }

    /**
     * Soft-delete a transaction atomically and write reversal entries to the financial ledger.
     */
    public function deleteTransaction(
        User $actor,
        Family $family,
        Transaction $transaction,
        ?Request $request = null
    ): void {
        if ($transaction->trashed()) {
            throw new BusinessRuleException(
                message: 'Transaksi ini sudah dihapus sebelumnya.',
                errorCode: 'TRANSACTION_ALREADY_DELETED',
                statusCode: 422
            );
        }

        DB::transaction(function () use ($actor, $family, $transaction, $request): void {
            /** @var Transaction $lockedTx */
            $lockedTx = Transaction::query()->whereKey($transaction->id)->lockForUpdate()->firstOrFail();

            $walletIds = array_filter([
                (int) $lockedTx->wallet_id,
                $lockedTx->destination_wallet_id !== null ? (int) $lockedTx->destination_wallet_id : null,
            ]);
            $this->ledgerService->lockWalletsInOrder($walletIds);

            $this->ledgerService->reverseActiveTransactionEntries(
                transaction: $lockedTx,
                actor: $actor,
                reason: 'Penghapusan transaksi'
            );

            $lockedTx->revision = $lockedTx->revision + 1;
            $lockedTx->save();
            $lockedTx->delete();

            $this->recordSyncOperation($lockedTx, $actor, SyncAction::DELETE, $request);

            $this->auditLog->record(
                action: 'transaction.deleted',
                auditable: $lockedTx,
                user: $actor,
                family: $family,
                oldValues: [
                    'uuid' => $lockedTx->uuid,
                    'type' => $lockedTx->type->value,
                    'amount' => (string) $lockedTx->amount,
                    'wallet_id' => $lockedTx->wallet_id,
                    'destination_wallet_id' => $lockedTx->destination_wallet_id,
                ],
                request: $request
            );
        });
    }

    /**
     * Restore a soft-deleted transaction and write new replacement ledger entries atomically.
     */
    public function restoreTransaction(
        User $actor,
        Family $family,
        Transaction $transaction,
        ?Request $request = null
    ): Transaction {
        if (! $transaction->trashed()) {
            throw new BusinessRuleException(
                message: 'Transaksi ini masih aktif dan tidak dalam status terhapus.',
                errorCode: 'TRANSACTION_NOT_DELETED',
                statusCode: 422
            );
        }

        return DB::transaction(function () use ($actor, $family, $transaction, $request): Transaction {
            /** @var Transaction $lockedTx */
            $lockedTx = Transaction::withTrashed()->whereKey($transaction->id)->lockForUpdate()->firstOrFail();

            $walletIds = array_filter([
                (int) $lockedTx->wallet_id,
                $lockedTx->destination_wallet_id !== null ? (int) $lockedTx->destination_wallet_id : null,
            ]);
            $this->ledgerService->lockWalletsInOrder($walletIds);

            $lockedTx->restore();
            $lockedTx->revision = $lockedTx->revision + 1;
            $lockedTx->save();

            $this->ledgerService->applyTransactionEntries($lockedTx, $actor);

            $this->recordSyncOperation($lockedTx, $actor, SyncAction::UPSERT, $request);

            $this->auditLog->record(
                action: 'transaction.restored',
                auditable: $lockedTx,
                user: $actor,
                family: $family,
                newValues: [
                    'uuid' => $lockedTx->uuid,
                    'type' => $lockedTx->type->value,
                    'amount' => (string) $lockedTx->amount,
                ],
                request: $request
            );

            return $lockedTx->fresh([
                'wallet',
                'destinationWallet',
                'category',
                'createdBy',
                'owner',
                'walletEntries.createdBy',
                'attachments',
            ]);
        });
    }

    public function uploadAttachment(
        User $actor,
        Transaction $transaction,
        UploadedFile $file,
        ?Request $request = null
    ): TransactionAttachment {
        $extension = strtolower($file->getClientOriginalExtension() ?: 'bin');
        $storedName = Str::uuid7()->toString().'.'.$extension;
        $directory = "families/{$transaction->family_id}/transactions/{$transaction->uuid}";
        $path = $file->storeAs($directory, $storedName, 'private');

        $realContent = $file->getContent();
        $checksum = hash('sha256', $realContent);

        return DB::transaction(function () use ($actor, $transaction, $file, $path, $checksum, $request): TransactionAttachment {
            $attachment = TransactionAttachment::query()->create([
                'family_id' => $transaction->family_id,
                'transaction_id' => $transaction->id,
                'uploaded_by_user_id' => $actor->id,
                'disk' => 'private',
                'file_path' => (string) $path,
                'original_name' => $file->getClientOriginalName(),
                'mime_type' => (string) $file->getClientMimeType(),
                'file_size' => (int) $file->getSize(),
                'checksum_sha256' => $checksum,
                'revision' => 1,
            ]);

            $this->auditLog->record(
                action: 'transaction.attachment_uploaded',
                auditable: $attachment,
                user: $actor,
                family: $transaction->family,
                newValues: [
                    'transaction_uuid' => $transaction->uuid,
                    'original_name' => $attachment->original_name,
                    'mime_type' => $attachment->mime_type,
                    'file_size' => $attachment->file_size,
                ],
                request: $request
            );

            return $attachment;
        });
    }

    public function resolveWalletInFamily(Family $family, string|int $identifier): Wallet
    {
        $query = Wallet::query()->where('family_id', $family->id);

        if (is_numeric($identifier) && ctype_digit((string) $identifier)) {
            $wallet = $query->where('id', (int) $identifier)->first();
        } else {
            $wallet = $query->where('uuid', (string) $identifier)->first();
        }

        if ($wallet === null) {
            throw new BusinessRuleException(
                message: 'Rekening yang dipilih tidak ditemukan atau bukan milik keluarga ini.',
                errorCode: 'WALLET_NOT_IN_FAMILY',
                statusCode: 422
            );
        }

        if ($wallet->is_archived) {
            throw new BusinessRuleException(
                message: "Rekening [{$wallet->name}] telah diarsipkan dan tidak dapat digunakan untuk transaksi baru.",
                errorCode: 'WALLET_ARCHIVED',
                statusCode: 422
            );
        }

        return $wallet;
    }

    public function resolveCategoryInFamily(Family $family, string|int $identifier): Category
    {
        $query = Category::query()->where(function ($q) use ($family): void {
            $q->where('family_id', $family->id)->orWhereNull('family_id');
        });

        if (is_numeric($identifier) && ctype_digit((string) $identifier)) {
            $category = $query->where('id', (int) $identifier)->first();
        } else {
            $category = $query->where('uuid', (string) $identifier)->first();
        }

        if ($category === null) {
            throw new BusinessRuleException(
                message: 'Kategori yang dipilih tidak ditemukan atau bukan milik keluarga ini.',
                errorCode: 'CATEGORY_NOT_IN_FAMILY',
                statusCode: 422
            );
        }

        return $category;
    }

    private function assertMemberCanUseWallet(FamilyMember $member, Wallet $wallet): void
    {
        if ($wallet->visibility === TransactionVisibility::PRIVATE) {
            if ($wallet->owner_user_id !== $member->user_id && ! $member->hasPermission('transaction.view_private')) {
                throw new BusinessRuleException(
                    message: 'Anda tidak memiliki akses untuk menggunakan rekening pribadi anggota lain.',
                    errorCode: 'FORBIDDEN_PRIVATE_WALLET',
                    statusCode: 403
                );
            }
        }
    }

    private function recordSyncOperation(
        Transaction $transaction,
        User $actor,
        SyncAction $action,
        ?Request $request = null
    ): void {
        $deviceId = null;
        if ($request !== null) {
            $deviceHeader = $request->header('X-Device-ID') ?? $request->header('X-Device-UUID');
            if (is_string($deviceHeader) && $deviceHeader !== '') {
                $deviceId = Device::query()
                    ->where('user_id', $actor->id)
                    ->where(function ($q) use ($deviceHeader): void {
                        $q->where('uuid', $deviceHeader)
                            ->orWhere('device_identifier', $deviceHeader);
                    })
                    ->value('id');
            }
        }

        SyncOperation::query()->create([
            'family_id' => $transaction->family_id,
            'user_id' => $actor->id,
            'device_id' => $deviceId,
            'entity_type' => 'transaction',
            'entity_uuid' => $transaction->uuid,
            'visibility' => $transaction->visibility->value,
            'owner_user_id' => $transaction->owner_user_id,
            'action' => $action->value,
            'entity_revision' => $transaction->revision,
            'payload' => [
                'id' => $transaction->id,
                'uuid' => $transaction->uuid,
                'family_id' => $transaction->family_id,
                'wallet_id' => $transaction->wallet_id,
                'destination_wallet_id' => $transaction->destination_wallet_id,
                'category_id' => $transaction->category_id,
                'type' => $transaction->type->value,
                'visibility' => $transaction->visibility->value,
                'amount' => (string) $transaction->amount,
                'transaction_date' => $transaction->transaction_date?->toIso8601String(),
                'description' => $transaction->description,
                'notes' => $transaction->notes,
                'reference_number' => $transaction->reference_number,
                'revision' => $transaction->revision,
                'deleted_at' => $transaction->deleted_at?->toIso8601String(),
            ],
            'created_at' => now(),
        ]);
    }
}
