<?php

declare(strict_types=1);

namespace App\Services;

use App\Enums\TransactionVisibility;
use App\Enums\WalletType;
use App\Exceptions\BusinessRuleException;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\Transaction;
use App\Models\User;
use App\Models\Wallet;
use App\Models\WalletEntry;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class WalletService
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
        $query = Wallet::query()
            ->forFamily($family)
            ->visibleToMember($member)
            ->with(['createdBy', 'owner']);

        if (isset($filters['type']) && $filters['type'] !== '') {
            $query->where('type', (string) $filters['type']);
        }

        if (isset($filters['visibility']) && $filters['visibility'] !== '') {
            $query->where('visibility', (string) $filters['visibility']);
        }

        if (array_key_exists('is_archived', $filters) && $filters['is_archived'] !== null && $filters['is_archived'] !== '') {
            $isArchived = filter_var($filters['is_archived'], FILTER_VALIDATE_BOOLEAN, FILTER_NULL_ON_FAILURE);
            if ($isArchived !== null) {
                $query->where('is_archived', $isArchived);
            }
        }

        if (isset($filters['search']) && trim((string) $filters['search']) !== '') {
            $search = trim((string) $filters['search']);
            $query->where(function ($q) use ($search): void {
                $q->where('name', 'like', "%{$search}%")
                    ->orWhere('institution_name', 'like', "%{$search}%")
                    ->orWhere('account_number', 'like', "%{$search}%");
            });
        }

        return $query
            ->orderBy('is_archived')
            ->orderBy('name')
            ->orderBy('id')
            ->paginate($perPage);
    }

    public function findInFamilyOrFail(Family $family, string|int $identifier): Wallet
    {
        $query = Wallet::query()
            ->forFamily($family)
            ->with(['createdBy', 'owner']);

        if (is_numeric($identifier) && ctype_digit((string) $identifier)) {
            $wallet = $query->where('id', (int) $identifier)->first();
        } else {
            $wallet = $query->where('uuid', (string) $identifier)->first();
        }

        if ($wallet === null) {
            throw new BusinessRuleException(
                message: 'Rekening atau dompet tidak ditemukan di keluarga ini.',
                errorCode: 'WALLET_NOT_FOUND',
                statusCode: 404
            );
        }

        return $wallet;
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function createWallet(
        User $actor,
        Family $family,
        array $data,
        ?Request $request = null
    ): Wallet {
        $initialBalance = $this->math->assertNonNegative((string) ($data['initial_balance'] ?? '0.00'));
        $visibility = (string) ($data['visibility'] ?? TransactionVisibility::SHARED->value);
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
                    message: 'Pemilik dompet pribadi harus merupakan anggota aktif keluarga ini.',
                    errorCode: 'INVALID_WALLET_OWNER',
                    statusCode: 422
                );
            }
            $ownerUserId = $candidateOwnerId;
        }

        return DB::transaction(function () use (
            $actor,
            $family,
            $data,
            $initialBalance,
            $visibility,
            $ownerUserId,
            $request
        ): Wallet {
            $wallet = Wallet::query()->create([
                'uuid' => $data['uuid'] ?? null,
                'family_id' => $family->id,
                'created_by_user_id' => $actor->id,
                'owner_user_id' => $ownerUserId,
                'name' => trim((string) $data['name']),
                'type' => (string) ($data['type'] ?? WalletType::CASH->value),
                'visibility' => $visibility,
                'currency_code' => strtoupper((string) ($data['currency_code'] ?? $family->currency_code)),
                'account_number' => $data['account_number'] ?? null,
                'institution_name' => $data['institution_name'] ?? null,
                'initial_balance' => $initialBalance,
                'cached_balance' => $initialBalance,
                'color' => $data['color'] ?? '#16A34A',
                'icon' => $data['icon'] ?? 'account_balance_wallet',
                'is_excluded_from_total' => (bool) ($data['is_excluded_from_total'] ?? false),
                'is_archived' => (bool) ($data['is_archived'] ?? false),
                'revision' => 1,
            ]);

            $this->auditLog->record(
                action: 'wallet.created',
                auditable: $wallet,
                user: $actor,
                family: $family,
                newValues: [
                    'name' => $wallet->name,
                    'type' => $wallet->type->value,
                    'visibility' => $wallet->visibility->value,
                    'initial_balance' => $wallet->initial_balance,
                ],
                request: $request
            );

            return $wallet->load(['createdBy', 'owner']);
        });
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function updateWallet(
        User $actor,
        Wallet $wallet,
        array $data,
        ?Request $request = null
    ): Wallet {
        if (array_key_exists('cached_balance', $data) || array_key_exists('balance', $data)) {
            throw new BusinessRuleException(
                message: 'Saldo rekening tidak dapat diubah secara langsung. Gunakan transaksi atau mekanisme ledger.',
                errorCode: 'DIRECT_BALANCE_MUTATION_FORBIDDEN',
                statusCode: 422
            );
        }

        if (array_key_exists('initial_balance', $data)) {
            $newInitial = $this->math->assertNonNegative((string) $data['initial_balance']);
            $currentInitial = $this->math->normalize((string) $wallet->initial_balance);

            if (! $this->math->equals($newInitial, $currentInitial)) {
                throw new BusinessRuleException(
                    message: 'Saldo awal tidak dapat diubah secara langsung setelah rekening dibuat. Gunakan transaksi penyesuaian ledger.',
                    errorCode: 'INITIAL_BALANCE_IMMUTABLE',
                    statusCode: 422
                );
            }
        }

        return DB::transaction(function () use ($actor, $wallet, $data, $request): Wallet {
            /** @var Wallet $lockedWallet */
            $lockedWallet = Wallet::query()->whereKey($wallet->id)->lockForUpdate()->firstOrFail();

            $oldValues = $lockedWallet->only([
                'name',
                'type',
                'visibility',
                'account_number',
                'institution_name',
                'color',
                'icon',
                'is_excluded_from_total',
                'is_archived',
            ]);

            if (isset($data['name'])) {
                $lockedWallet->name = trim((string) $data['name']);
            }
            if (isset($data['type'])) {
                $lockedWallet->type = (string) $data['type'];
            }
            if (isset($data['visibility'])) {
                $lockedWallet->visibility = (string) $data['visibility'];
            }
            if (array_key_exists('account_number', $data)) {
                $lockedWallet->account_number = $data['account_number'];
            }
            if (array_key_exists('institution_name', $data)) {
                $lockedWallet->institution_name = $data['institution_name'];
            }
            if (array_key_exists('color', $data)) {
                $lockedWallet->color = $data['color'];
            }
            if (array_key_exists('icon', $data)) {
                $lockedWallet->icon = $data['icon'];
            }
            if (array_key_exists('is_excluded_from_total', $data)) {
                $lockedWallet->is_excluded_from_total = (bool) $data['is_excluded_from_total'];
            }
            if (array_key_exists('is_archived', $data)) {
                $lockedWallet->is_archived = (bool) $data['is_archived'];
            }

            $lockedWallet->revision = $lockedWallet->revision + 1;
            $lockedWallet->save();

            // Always verify cached_balance stays reconciled with the ledger
            $this->ledgerService->reconcileWallet($lockedWallet);

            $this->auditLog->record(
                action: 'wallet.updated',
                auditable: $lockedWallet,
                user: $actor,
                family: $lockedWallet->family,
                oldValues: $oldValues,
                newValues: $lockedWallet->only(array_keys($oldValues)),
                request: $request
            );

            return $lockedWallet->fresh(['createdBy', 'owner']);
        });
    }

    public function deleteWallet(User $actor, Wallet $wallet, ?Request $request = null): void
    {
        $hasTransactions = Transaction::withTrashed()
            ->where(function ($q) use ($wallet): void {
                $q->where('wallet_id', $wallet->id)
                    ->orWhere('destination_wallet_id', $wallet->id);
            })
            ->exists();

        $hasEntries = WalletEntry::query()->where('wallet_id', $wallet->id)->exists();

        if ($hasTransactions || $hasEntries) {
            throw new BusinessRuleException(
                message: 'Rekening yang sudah memiliki riwayat transaksi atau mutasi ledger tidak dapat dihapus. Silakan arsipkan rekening tersebut.',
                errorCode: 'WALLET_HAS_LEDGER_HISTORY',
                statusCode: 422
            );
        }

        DB::transaction(function () use ($actor, $wallet, $request): void {
            $wallet->increment('revision');
            $wallet->delete();

            $this->auditLog->record(
                action: 'wallet.deleted',
                auditable: $wallet,
                user: $actor,
                family: $wallet->family,
                oldValues: ['name' => $wallet->name],
                request: $request
            );
        });
    }

    public function paginateEntries(Wallet $wallet, int $perPage = 20): LengthAwarePaginator
    {
        return WalletEntry::query()
            ->where('wallet_id', $wallet->id)
            ->with(['createdBy', 'transaction', 'reversedEntry'])
            ->orderByDesc('occurred_at')
            ->orderByDesc('id')
            ->paginate($perPage);
    }
}
