<?php

declare(strict_types=1);

namespace App\Services;

use App\Enums\LedgerDirection;
use App\Enums\LedgerEntryType;
use App\Enums\TransactionType;
use App\Models\Transaction;
use App\Models\User;
use App\Models\Wallet;
use App\Models\WalletEntry;
use DateTimeInterface;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;

class LedgerService
{
    public function __construct(
        private readonly FinancialMathService $math
    ) {}

    /**
     * Lock one or more wallets in deterministic ascending ID order to prevent deadlocks.
     *
     * @param  array<int, int>  $walletIds
     * @return Collection<int, Wallet>
     */
    public function lockWalletsInOrder(array $walletIds): Collection
    {
        $uniqueIds = array_values(array_unique(array_filter(array_map('intval', $walletIds))));
        sort($uniqueIds);

        if ($uniqueIds === []) {
            return collect();
        }

        return Wallet::query()
            ->whereIn('id', $uniqueIds)
            ->orderBy('id')
            ->lockForUpdate()
            ->get()
            ->keyBy('id');
    }

    /**
     * Record a new immutable ledger entry for a wallet and recalculate cached_balance from ledger.
     */
    public function recordEntry(
        Wallet $wallet,
        User $actor,
        LedgerEntryType $entryType,
        LedgerDirection $direction,
        string|int $amount,
        ?int $transactionId = null,
        ?int $reversedEntryId = null,
        ?string $description = null,
        ?DateTimeInterface $occurredAt = null
    ): WalletEntry {
        $positiveAmount = $this->math->assertPositive($amount);

        return DB::transaction(function () use (
            $wallet,
            $actor,
            $entryType,
            $direction,
            $positiveAmount,
            $transactionId,
            $reversedEntryId,
            $description,
            $occurredAt
        ): WalletEntry {
            /** @var Wallet $lockedWallet */
            $lockedWallet = Wallet::query()->whereKey($wallet->id)->lockForUpdate()->firstOrFail();

            $balanceSummary = $this->calculateBalanceSummary($lockedWallet);
            $balanceBefore = $balanceSummary['calculated_balance'];

            $balanceAfter = $direction === LedgerDirection::CREDIT
                ? $this->math->add($balanceBefore, $positiveAmount)
                : $this->math->subtract($balanceBefore, $positiveAmount);

            $entry = WalletEntry::query()->create([
                'family_id' => $lockedWallet->family_id,
                'wallet_id' => $lockedWallet->id,
                'transaction_id' => $transactionId,
                'reversed_entry_id' => $reversedEntryId,
                'created_by_user_id' => $actor->id,
                'entry_type' => $entryType,
                'direction' => $direction,
                'amount' => $positiveAmount,
                'balance_before' => $balanceBefore,
                'balance_after' => $balanceAfter,
                'occurred_at' => $occurredAt ?? now(),
                'description' => $description,
                'created_at' => now(),
            ]);

            $lockedWallet->forceFill([
                'cached_balance' => $balanceAfter,
                'revision' => $lockedWallet->revision + 1,
            ])->save();

            return $entry;
        });
    }

    /**
     * Apply ledger entries for a newly created, updated, or restored Transaction.
     * - Income: 1 credit entry on wallet_id
     * - Expense: 1 debit entry on wallet_id
     * - Transfer: 1 debit entry on wallet_id (source) AND 1 credit entry on destination_wallet_id
     *
     * @return Collection<int, WalletEntry>
     */
    public function applyTransactionEntries(Transaction $transaction, User $actor): Collection
    {
        return DB::transaction(function () use ($transaction, $actor): Collection {
            $walletIds = array_filter([
                (int) $transaction->wallet_id,
                $transaction->destination_wallet_id !== null ? (int) $transaction->destination_wallet_id : null,
            ]);

            $lockedWallets = $this->lockWalletsInOrder($walletIds);
            /** @var Wallet $primaryWallet */
            $primaryWallet = $lockedWallets->get((int) $transaction->wallet_id);

            $createdEntries = collect();
            $amount = $this->math->assertPositive((string) $transaction->amount);
            $occurredAt = $transaction->transaction_date ?? now();

            if ($transaction->type === TransactionType::INCOME) {
                $createdEntries->push($this->recordEntry(
                    wallet: $primaryWallet,
                    actor: $actor,
                    entryType: LedgerEntryType::INCOME,
                    direction: LedgerDirection::CREDIT,
                    amount: $amount,
                    transactionId: $transaction->id,
                    description: $transaction->description ?? 'Pemasukan',
                    occurredAt: $occurredAt
                ));
            } elseif ($transaction->type === TransactionType::EXPENSE) {
                $createdEntries->push($this->recordEntry(
                    wallet: $primaryWallet,
                    actor: $actor,
                    entryType: LedgerEntryType::EXPENSE,
                    direction: LedgerDirection::DEBIT,
                    amount: $amount,
                    transactionId: $transaction->id,
                    description: $transaction->description ?? 'Pengeluaran',
                    occurredAt: $occurredAt
                ));
            } elseif ($transaction->type === TransactionType::TRANSFER) {
                /** @var Wallet $destinationWallet */
                $destinationWallet = $lockedWallets->get((int) $transaction->destination_wallet_id);

                $createdEntries->push($this->recordEntry(
                    wallet: $primaryWallet,
                    actor: $actor,
                    entryType: LedgerEntryType::TRANSFER_OUT,
                    direction: LedgerDirection::DEBIT,
                    amount: $amount,
                    transactionId: $transaction->id,
                    description: $transaction->description ?? "Transfer keluar ke {$destinationWallet->name}",
                    occurredAt: $occurredAt
                ));

                $createdEntries->push($this->recordEntry(
                    wallet: $destinationWallet,
                    actor: $actor,
                    entryType: LedgerEntryType::TRANSFER_IN,
                    direction: LedgerDirection::CREDIT,
                    amount: $amount,
                    transactionId: $transaction->id,
                    description: $transaction->description ?? "Transfer masuk dari {$primaryWallet->name}",
                    occurredAt: $occurredAt
                ));
            }

            return $createdEntries;
        });
    }

    /**
     * Create immutable reversal entries for all currently active (unreversed) ledger entries
     * belonging to the given Transaction.
     *
     * @return Collection<int, WalletEntry>
     */
    public function reverseActiveTransactionEntries(
        Transaction $transaction,
        User $actor,
        string $reason = 'Koreksi atau pembatalan transaksi'
    ): Collection {
        return DB::transaction(function () use ($transaction, $actor, $reason): Collection {
            $allEntries = WalletEntry::query()
                ->where('transaction_id', $transaction->id)
                ->orderBy('id')
                ->lockForUpdate()
                ->get();

            $alreadyReversedIds = $allEntries
                ->whereNotNull('reversed_entry_id')
                ->pluck('reversed_entry_id')
                ->map(fn ($id) => (int) $id)
                ->all();

            $activeEntries = $allEntries->filter(function (WalletEntry $entry) use ($alreadyReversedIds): bool {
                return $entry->entry_type !== LedgerEntryType::REVERSAL
                    && ! in_array((int) $entry->id, $alreadyReversedIds, true);
            });

            if ($activeEntries->isEmpty()) {
                return collect();
            }

            $walletIds = $activeEntries->pluck('wallet_id')->unique()->all();
            $lockedWallets = $this->lockWalletsInOrder($walletIds);

            $reversalEntries = collect();

            foreach ($activeEntries as $activeEntry) {
                /** @var Wallet $wallet */
                $wallet = $lockedWallets->get((int) $activeEntry->wallet_id);

                $reversalEntries->push($this->recordEntry(
                    wallet: $wallet,
                    actor: $actor,
                    entryType: LedgerEntryType::REVERSAL,
                    direction: $activeEntry->direction->opposite(),
                    amount: (string) $activeEntry->amount,
                    transactionId: $transaction->id,
                    reversedEntryId: $activeEntry->id,
                    description: trim("{$reason} (Reversal #{$activeEntry->id})"),
                    occurredAt: now()
                ));
            }

            return $reversalEntries;
        });
    }

    /**
     * Calculate authoritative wallet balance using:
     * Saldo = Initial Balance + Total Credit - Total Debit
     *
     * @return array{
     *     initial_balance: string,
     *     total_credit: string,
     *     total_debit: string,
     *     calculated_balance: string,
     *     cached_balance: string,
     *     is_reconciled: bool,
     *     entries_count: int
     * }
     */
    public function calculateBalanceSummary(Wallet $wallet): array
    {
        $initialBalance = $this->math->normalize((string) $wallet->initial_balance);
        $cachedBalance = $this->math->normalize((string) $wallet->cached_balance);

        $aggregates = WalletEntry::query()
            ->where('wallet_id', $wallet->id)
            ->selectRaw("
                COUNT(*) as entries_count,
                COALESCE(SUM(CASE WHEN direction = 'credit' THEN amount ELSE 0 END), 0) as total_credit,
                COALESCE(SUM(CASE WHEN direction = 'debit' THEN amount ELSE 0 END), 0) as total_debit
            ")
            ->first();

        $totalCredit = $this->math->normalize((string) ($aggregates->total_credit ?? '0.00'));
        $totalDebit = $this->math->normalize((string) ($aggregates->total_debit ?? '0.00'));
        $entriesCount = (int) ($aggregates->entries_count ?? 0);

        $calculatedBalance = $this->math->calculateLedgerBalance(
            initialBalance: $initialBalance,
            totalCredit: $totalCredit,
            totalDebit: $totalDebit
        );

        return [
            'initial_balance' => $initialBalance,
            'total_credit' => $totalCredit,
            'total_debit' => $totalDebit,
            'calculated_balance' => $calculatedBalance,
            'cached_balance' => $cachedBalance,
            'is_reconciled' => $this->math->equals($calculatedBalance, $cachedBalance),
            'entries_count' => $entriesCount,
        ];
    }

    /**
     * Reconcile wallet cached_balance against the immutable ledger entries and initial_balance.
     *
     * @return array{
     *     initial_balance: string,
     *     total_credit: string,
     *     total_debit: string,
     *     calculated_balance: string,
     *     cached_balance: string,
     *     previous_cached_balance: string,
     *     was_discrepant: bool,
     *     is_reconciled: bool,
     *     entries_count: int
     * }
     */
    public function reconcileWallet(Wallet $wallet): array
    {
        return DB::transaction(function () use ($wallet): array {
            /** @var Wallet $lockedWallet */
            $lockedWallet = Wallet::query()->whereKey($wallet->id)->lockForUpdate()->firstOrFail();

            $summary = $this->calculateBalanceSummary($lockedWallet);
            $previousCached = $summary['cached_balance'];
            $wasDiscrepant = ! $summary['is_reconciled'];

            if ($wasDiscrepant) {
                $lockedWallet->forceFill([
                    'cached_balance' => $summary['calculated_balance'],
                ])->save();

                $summary['cached_balance'] = $summary['calculated_balance'];
                $summary['is_reconciled'] = true;
            }

            $summary['previous_cached_balance'] = $previousCached;
            $summary['was_discrepant'] = $wasDiscrepant;

            return $summary;
        });
    }
}
