<?php

declare(strict_types=1);

namespace App\Services;

use App\Enums\CategoryType;
use App\Enums\DebtType;
use App\Enums\LedgerDirection;
use App\Enums\TransactionType;
use App\Enums\TransactionVisibility;
use App\Exceptions\BusinessRuleException;
use App\Models\AppNotification;
use App\Models\Bill;
use App\Models\Category;
use App\Models\Debt;
use App\Models\DebtPayment;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\RecurringTransaction;
use App\Models\SavingsEntry;
use App\Models\SavingsGoal;
use App\Models\Transaction;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class FinancialPlanningService
{
    public function __construct(
        private readonly FinancialMathService $math,
        private readonly TransactionService $transactionService,
        private readonly AuditLogService $auditLog
    ) {}

    // =========================================================================
    // 1. SAVINGS GOALS & SAVINGS ENTRIES
    // =========================================================================

    public function paginateSavingsGoals(Family $family, int $perPage = 20): LengthAwarePaginator
    {
        return SavingsGoal::query()
            ->forFamily($family)
            ->with(['linkedWallet', 'createdBy', 'entries'])
            ->orderBy('status')
            ->orderBy('target_date')
            ->orderByDesc('id')
            ->paginate($perPage);
    }

    public function findSavingsGoalInFamilyOrFail(Family $family, string|int $identifier): SavingsGoal
    {
        $query = SavingsGoal::query()->forFamily($family)->with(['linkedWallet', 'createdBy', 'entries']);

        $goal = is_numeric($identifier) && ctype_digit((string) $identifier)
            ? $query->where('id', (int) $identifier)->first()
            : $query->where('uuid', (string) $identifier)->first();

        if ($goal === null) {
            throw new BusinessRuleException(
                message: 'Target tabungan tidak ditemukan di keluarga ini.',
                errorCode: 'SAVINGS_GOAL_NOT_FOUND',
                statusCode: 404
            );
        }

        return $goal;
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function createSavingsGoal(
        User $actor,
        Family $family,
        array $data,
        ?Request $request = null
    ): SavingsGoal {
        $targetAmount = $this->math->assertPositive((string) $data['target_amount']);

        $linkedWalletId = null;
        if (! empty($data['linked_wallet_id'])) {
            $linkedWallet = $this->transactionService->resolveWalletInFamily($family, $data['linked_wallet_id']);
            $linkedWalletId = $linkedWallet->id;
        }

        return DB::transaction(function () use ($actor, $family, $data, $targetAmount, $linkedWalletId, $request): SavingsGoal {
            $goal = SavingsGoal::query()->create([
                'uuid' => $data['uuid'] ?? null,
                'family_id' => $family->id,
                'linked_wallet_id' => $linkedWalletId,
                'created_by_user_id' => $actor->id,
                'name' => trim((string) $data['name']),
                'target_amount' => $targetAmount,
                'current_amount' => '0.00',
                'target_date' => $data['target_date'] ?? null,
                'color' => $data['color'] ?? '#16A34A',
                'icon' => $data['icon'] ?? 'savings',
                'status' => 'active',
                'revision' => 1,
            ]);

            $this->auditLog->record(
                action: 'savings_goal.created',
                auditable: $goal,
                user: $actor,
                family: $family,
                newValues: [
                    'name' => $goal->name,
                    'target_amount' => (string) $goal->target_amount,
                    'linked_wallet_id' => $goal->linked_wallet_id,
                ],
                request: $request
            );

            return $goal->load(['linkedWallet', 'createdBy', 'entries']);
        });
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function updateSavingsGoal(
        User $actor,
        Family $family,
        SavingsGoal $goal,
        array $data,
        ?Request $request = null
    ): SavingsGoal {
        return DB::transaction(function () use ($actor, $family, $goal, $data, $request): SavingsGoal {
            $oldValues = [
                'name' => $goal->name,
                'target_amount' => (string) $goal->target_amount,
                'status' => $goal->status,
            ];

            $updates = [
                'revision' => $goal->revision + 1,
            ];
            if (array_key_exists('name', $data)) {
                $updates['name'] = trim((string) $data['name']);
            }
            if (array_key_exists('target_amount', $data)) {
                $updates['target_amount'] = $this->math->assertPositive((string) $data['target_amount']);
            }
            if (array_key_exists('target_date', $data)) {
                $updates['target_date'] = $data['target_date'];
            }
            if (array_key_exists('color', $data)) {
                $updates['color'] = $data['color'];
            }
            if (array_key_exists('icon', $data)) {
                $updates['icon'] = $data['icon'];
            }
            if (array_key_exists('status', $data)) {
                $updates['status'] = $data['status'];
            }

            $goal->forceFill($updates)->save();

            $this->auditLog->record(
                action: 'savings_goal.updated',
                auditable: $goal,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                newValues: [
                    'name' => $goal->name,
                    'target_amount' => (string) $goal->target_amount,
                    'status' => $goal->status,
                ],
                request: $request
            );

            return $goal->fresh(['linkedWallet', 'createdBy', 'entries']);
        });
    }

    public function deleteSavingsGoal(
        User $actor,
        Family $family,
        SavingsGoal $goal,
        ?Request $request = null
    ): void {
        DB::transaction(function () use ($actor, $family, $goal, $request): void {
            $oldValues = [
                'name' => $goal->name,
                'target_amount' => (string) $goal->target_amount,
                'current_amount' => (string) $goal->current_amount,
            ];

            $goal->delete();

            $this->auditLog->record(
                action: 'savings_goal.deleted',
                auditable: $goal,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                request: $request
            );
        });
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function updateDebt(
        User $actor,
        Family $family,
        Debt $debt,
        array $data,
        ?Request $request = null
    ): Debt {
        return DB::transaction(function () use ($actor, $family, $debt, $data, $request): Debt {
            $oldValues = [
                'counterparty_name' => $debt->counterparty_name,
                'principal_amount' => (string) $debt->principal_amount,
                'status' => $debt->status,
            ];

            $updates = [
                'revision' => $debt->revision + 1,
            ];
            if (array_key_exists('counterparty_name', $data)) {
                $updates['counterparty_name'] = trim((string) $data['counterparty_name']);
            }
            if (array_key_exists('counterparty_contact', $data)) {
                $updates['counterparty_contact'] = $data['counterparty_contact'];
            }
            if (array_key_exists('principal_amount', $data)) {
                $newPrincipal = $this->math->assertPositive((string) $data['principal_amount']);
                $updates['principal_amount'] = $newPrincipal;
                $remaining = $this->math->subtract($newPrincipal, (string) $debt->paid_amount);
                $updates['remaining_amount'] = $this->math->compare($remaining, '0.00') < 0 ? '0.00' : $remaining;
            }
            if (array_key_exists('due_date', $data)) {
                $updates['due_date'] = $data['due_date'];
            }
            if (array_key_exists('notes', $data)) {
                $updates['notes'] = $data['notes'];
            }
            if (array_key_exists('status', $data)) {
                $updates['status'] = $data['status'];
            }

            $debt->forceFill($updates)->save();

            $this->auditLog->record(
                action: 'debt.updated',
                auditable: $debt,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                newValues: [
                    'counterparty_name' => $debt->counterparty_name,
                    'principal_amount' => (string) $debt->principal_amount,
                    'status' => $debt->status,
                ],
                request: $request
            );

            return $debt->fresh(['payments']);
        });
    }

    public function deleteDebt(
        User $actor,
        Family $family,
        Debt $debt,
        ?Request $request = null
    ): void {
        DB::transaction(function () use ($actor, $family, $debt, $request): void {
            $oldValues = [
                'counterparty_name' => $debt->counterparty_name,
                'principal_amount' => (string) $debt->principal_amount,
            ];

            $debt->delete();

            $this->auditLog->record(
                action: 'debt.deleted',
                auditable: $debt,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                request: $request
            );
        });
    }

    public function findBillInFamilyOrFail(Family $family, string|int $identifier): Bill
    {
        $query = Bill::query()->forFamily($family);

        $bill = is_numeric($identifier) && ctype_digit((string) $identifier)
            ? $query->where('id', (int) $identifier)->first()
            : $query->where('uuid', (string) $identifier)->first();

        if ($bill === null) {
            throw new BusinessRuleException(
                message: 'Tagihan rutin tidak ditemukan di keluarga ini.',
                errorCode: 'BILL_NOT_FOUND',
                statusCode: 404
            );
        }

        return $bill;
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function updateBill(
        User $actor,
        Family $family,
        Bill $bill,
        array $data,
        ?Request $request = null
    ): Bill {
        return DB::transaction(function () use ($actor, $family, $bill, $data, $request): Bill {
            $oldValues = [
                'name' => $bill->name,
                'amount' => (string) $bill->amount,
                'is_active' => $bill->is_active,
            ];

            $updates = [
                'revision' => $bill->revision + 1,
            ];
            if (array_key_exists('name', $data)) {
                $updates['name'] = trim((string) $data['name']);
            }
            if (array_key_exists('amount', $data)) {
                $updates['amount'] = $this->math->assertPositive((string) $data['amount']);
            }
            if (array_key_exists('next_due_date', $data)) {
                $updates['next_due_date'] = $data['next_due_date'];
            }
            if (array_key_exists('frequency', $data)) {
                $updates['frequency'] = $data['frequency'];
            }
            if (array_key_exists('is_active', $data)) {
                $updates['is_active'] = (bool) $data['is_active'];
            }

            $bill->forceFill($updates)->save();

            $this->auditLog->record(
                action: 'bill.updated',
                auditable: $bill,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                newValues: [
                    'name' => $bill->name,
                    'amount' => (string) $bill->amount,
                    'is_active' => $bill->is_active,
                ],
                request: $request
            );

            return $bill->fresh();
        });
    }

    public function deleteBill(
        User $actor,
        Family $family,
        Bill $bill,
        ?Request $request = null
    ): void {
        DB::transaction(function () use ($actor, $family, $bill, $request): void {
            $oldValues = [
                'name' => $bill->name,
                'amount' => (string) $bill->amount,
            ];

            $bill->delete();

            $this->auditLog->record(
                action: 'bill.deleted',
                auditable: $bill,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                request: $request
            );
        });
    }

    /**
     * Record a traceable savings deposit (`credit`) or withdrawal (`debit`).
     * Business Rule:
     * - If `wallet_id` is provided and differs from `goal->linked_wallet_id` (when linked_wallet_id is set),
     *   an internal atomic `transfer` transaction is recorded between the two wallets so that
     *   internal savings contributions NEVER count as household expenses!
     *
     * @param  array<string, mixed>  $data
     */
    public function recordSavingsEntry(
        User $actor,
        Family $family,
        FamilyMember $member,
        SavingsGoal $goal,
        array $data,
        ?Request $request = null
    ): SavingsEntry {
        $direction = LedgerDirection::from((string) ($data['direction'] ?? 'credit'));
        $amount = $this->math->assertPositive((string) $data['amount']);

        return DB::transaction(function () use ($actor, $family, $member, $goal, $direction, $amount, $data, $request): SavingsEntry {
            /** @var SavingsGoal $lockedGoal */
            $lockedGoal = SavingsGoal::query()->whereKey($goal->id)->lockForUpdate()->firstOrFail();

            $currentAmount = $this->math->normalize((string) $lockedGoal->current_amount);

            if ($direction === LedgerDirection::DEBIT && $this->math->compare($amount, $currentAmount) > 0) {
                throw new BusinessRuleException(
                    message: 'Nominal penarikan tabungan tidak boleh melebihi saldo tabungan yang terkumpul.',
                    errorCode: 'INSUFFICIENT_SAVINGS_BALANCE',
                    statusCode: 422
                );
            }

            $wallet = null;
            if (! empty($data['wallet_id'])) {
                $wallet = $this->transactionService->resolveWalletInFamily($family, $data['wallet_id']);
            }

            $linkedTransaction = null;
            if ($wallet !== null && $lockedGoal->linked_wallet_id !== null && $wallet->id !== $lockedGoal->linked_wallet_id) {
                $sourceWalletId = $direction === LedgerDirection::CREDIT
                    ? $wallet->id
                    : $lockedGoal->linked_wallet_id;
                $destWalletId = $direction === LedgerDirection::CREDIT
                    ? $lockedGoal->linked_wallet_id
                    : $wallet->id;

                $linkedTransaction = $this->transactionService->createTransaction(
                    actor: $actor,
                    family: $family,
                    actorMembership: $member,
                    data: [
                        'type' => TransactionType::TRANSFER->value,
                        'visibility' => TransactionVisibility::SHARED->value,
                        'wallet_id' => $sourceWalletId,
                        'destination_wallet_id' => $destWalletId,
                        'amount' => $amount,
                        'transaction_date' => $data['entry_date'] ?? now(),
                        'description' => $direction === LedgerDirection::CREDIT
                            ? "Setoran Tabungan: {$lockedGoal->name}"
                            : "Penarikan Tabungan: {$lockedGoal->name}",
                        'notes' => $data['notes'] ?? null,
                    ],
                    request: $request
                );
            }

            $entry = SavingsEntry::query()->create([
                'uuid' => $data['uuid'] ?? null,
                'family_id' => $family->id,
                'savings_goal_id' => $lockedGoal->id,
                'wallet_id' => $wallet?->id ?? $lockedGoal->linked_wallet_id,
                'transaction_id' => $linkedTransaction?->id,
                'created_by_user_id' => $actor->id,
                'direction' => $direction->value,
                'amount' => $amount,
                'entry_date' => $data['entry_date'] ?? now(),
                'notes' => $data['notes'] ?? null,
                'revision' => 1,
            ]);

            $newCurrent = $direction === LedgerDirection::CREDIT
                ? $this->math->add($currentAmount, $amount)
                : $this->math->subtract($currentAmount, $amount);

            $newStatus = $this->math->compare($newCurrent, (string) $lockedGoal->target_amount) >= 0
                ? 'completed'
                : 'active';

            $lockedGoal->forceFill([
                'current_amount' => $newCurrent,
                'status' => $newStatus,
                'revision' => $lockedGoal->revision + 1,
            ])->save();

            if ($newStatus === 'completed') {
                $this->notifyFamilyMember(
                    family: $family,
                    user: $actor,
                    type: 'savings.goal_completed',
                    title: 'Target Tabungan Tercapai!',
                    body: "Selamat! Target tabungan [{$lockedGoal->name}] telah mencapai 100%.",
                    data: ['savings_goal_uuid' => $lockedGoal->uuid]
                );
            }

            $this->auditLog->record(
                action: 'savings_goal.entry_recorded',
                auditable: $entry,
                user: $actor,
                family: $family,
                newValues: [
                    'savings_goal_id' => $lockedGoal->id,
                    'direction' => $direction->value,
                    'amount' => $amount,
                    'new_current_amount' => $newCurrent,
                ],
                request: $request
            );

            return $entry->load(['savingsGoal', 'wallet', 'transaction', 'createdBy']);
        });
    }

    // =========================================================================
    // 2. DEBTS & RECEIVABLES + OVERPAYMENT PROTECTION
    // =========================================================================

    public function paginateDebts(Family $family, ?string $type = null, int $perPage = 20): LengthAwarePaginator
    {
        $query = Debt::query()
            ->forFamily($family)
            ->with(['createdBy', 'payments.wallet']);

        if ($type !== null && $type !== '') {
            $query->where('type', $type);
        }

        return $query
            ->orderBy('status')
            ->orderBy('due_date')
            ->orderByDesc('id')
            ->paginate($perPage);
    }

    public function findDebtInFamilyOrFail(Family $family, string|int $identifier): Debt
    {
        $query = Debt::query()->forFamily($family)->with(['createdBy', 'payments.wallet']);

        $debt = is_numeric($identifier) && ctype_digit((string) $identifier)
            ? $query->where('id', (int) $identifier)->first()
            : $query->where('uuid', (string) $identifier)->first();

        if ($debt === null) {
            throw new BusinessRuleException(
                message: 'Catatan utang atau piutang tidak ditemukan di keluarga ini.',
                errorCode: 'DEBT_NOT_FOUND',
                statusCode: 404
            );
        }

        return $debt;
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function createDebt(
        User $actor,
        Family $family,
        array $data,
        ?Request $request = null
    ): Debt {
        $principal = $this->math->assertPositive((string) $data['principal_amount']);

        return DB::transaction(function () use ($actor, $family, $data, $principal, $request): Debt {
            $debt = Debt::query()->create([
                'uuid' => $data['uuid'] ?? null,
                'family_id' => $family->id,
                'created_by_user_id' => $actor->id,
                'type' => (string) $data['type'],
                'counterparty_name' => trim((string) $data['counterparty_name']),
                'counterparty_contact' => $data['counterparty_contact'] ?? null,
                'principal_amount' => $principal,
                'remaining_amount' => $principal,
                'start_date' => $data['start_date'] ?? now()->toDateString(),
                'due_date' => $data['due_date'] ?? null,
                'status' => 'active',
                'notes' => $data['notes'] ?? null,
                'revision' => 1,
            ]);

            $this->auditLog->record(
                action: 'debt.created',
                auditable: $debt,
                user: $actor,
                family: $family,
                newValues: [
                    'type' => $debt->type->value,
                    'counterparty_name' => $debt->counterparty_name,
                    'principal_amount' => (string) $debt->principal_amount,
                ],
                request: $request
            );

            return $debt->load(['createdBy', 'payments']);
        });
    }

    /**
     * Record a debt payment (`payable` or `receivable`) with strict overpayment protection.
     *
     * @param  array<string, mixed>  $data
     */
    public function recordDebtPayment(
        User $actor,
        Family $family,
        FamilyMember $member,
        Debt $debt,
        array $data,
        ?Request $request = null
    ): DebtPayment {
        $amount = $this->math->assertPositive((string) $data['amount']);
        $allowOverpayment = (bool) ($data['allow_overpayment'] ?? false);

        return DB::transaction(function () use ($actor, $family, $member, $debt, $amount, $allowOverpayment, $data, $request): DebtPayment {
            /** @var Debt $lockedDebt */
            $lockedDebt = Debt::query()->whereKey($debt->id)->lockForUpdate()->firstOrFail();

            if ($lockedDebt->status === 'paid') {
                throw new BusinessRuleException(
                    message: 'Catatan utang/piutang ini sudah lunas.',
                    errorCode: 'DEBT_ALREADY_PAID',
                    statusCode: 422
                );
            }

            $remainingBefore = $this->math->normalize((string) $lockedDebt->remaining_amount);

            if (! $allowOverpayment && $this->math->compare($amount, $remainingBefore) > 0) {
                throw new BusinessRuleException(
                    message: "Nominal pembayaran ({$amount}) melebihi sisa pokok utang/piutang ({$remainingBefore}).",
                    errorCode: 'DEBT_OVERPAYMENT_FORBIDDEN',
                    statusCode: 422
                );
            }

            $wallet = null;
            $linkedTransaction = null;
            if (! empty($data['wallet_id'])) {
                $wallet = $this->transactionService->resolveWalletInFamily($family, $data['wallet_id']);

                $txType = $lockedDebt->type === DebtType::PAYABLE
                    ? TransactionType::EXPENSE
                    : TransactionType::INCOME;

                $catType = $txType === TransactionType::EXPENSE
                    ? CategoryType::EXPENSE
                    : CategoryType::INCOME;

                $category = Category::query()
                    ->where(function ($q) use ($family): void {
                        $q->where('family_id', $family->id)->orWhereNull('family_id');
                    })
                    ->where('type', $catType->value)
                    ->orderBy('sort_order')
                    ->firstOrFail();

                $linkedTransaction = $this->transactionService->createTransaction(
                    actor: $actor,
                    family: $family,
                    actorMembership: $member,
                    data: [
                        'type' => $txType->value,
                        'visibility' => TransactionVisibility::SHARED->value,
                        'wallet_id' => $wallet->id,
                        'category_id' => $category->id,
                        'amount' => $amount,
                        'transaction_date' => $data['payment_date'] ?? now(),
                        'description' => $lockedDebt->type === DebtType::PAYABLE
                            ? "Pembayaran Utang kepada {$lockedDebt->counterparty_name}"
                            : "Penerimaan Piutang dari {$lockedDebt->counterparty_name}",
                        'notes' => $data['notes'] ?? null,
                    ],
                    request: $request
                );
            }

            $payment = DebtPayment::query()->create([
                'uuid' => $data['uuid'] ?? null,
                'family_id' => $family->id,
                'debt_id' => $lockedDebt->id,
                'wallet_id' => $wallet?->id,
                'transaction_id' => $linkedTransaction?->id,
                'created_by_user_id' => $actor->id,
                'amount' => $amount,
                'payment_date' => $data['payment_date'] ?? now(),
                'notes' => $data['notes'] ?? null,
                'revision' => 1,
            ]);

            $rawRemainingAfter = $this->math->subtract($remainingBefore, $amount);
            $remainingAfter = $this->math->compare($rawRemainingAfter, '0.00') <= 0
                ? '0.00'
                : $rawRemainingAfter;

            $newStatus = $this->math->compare($remainingAfter, '0.00') === 0 ? 'paid' : 'active';

            $lockedDebt->forceFill([
                'remaining_amount' => $remainingAfter,
                'status' => $newStatus,
                'revision' => $lockedDebt->revision + 1,
            ])->save();

            $this->auditLog->record(
                action: 'debt.payment_recorded',
                auditable: $payment,
                user: $actor,
                family: $family,
                newValues: [
                    'debt_id' => $lockedDebt->id,
                    'amount' => $amount,
                    'remaining_before' => $remainingBefore,
                    'remaining_after' => $remainingAfter,
                    'status' => $newStatus,
                ],
                request: $request
            );

            return $payment->load(['debt', 'wallet', 'transaction', 'createdBy']);
        });
    }

    // =========================================================================
    // 3. BILLS & RECURRING TRANSACTIONS
    // =========================================================================

    public function paginateBills(Family $family, int $perPage = 20): LengthAwarePaginator
    {
        return Bill::query()
            ->forFamily($family)
            ->with(['category', 'defaultWallet', 'createdBy'])
            ->orderByDesc('is_active')
            ->orderBy('next_due_date')
            ->orderByDesc('id')
            ->paginate($perPage);
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function createBill(
        User $actor,
        Family $family,
        array $data,
        ?Request $request = null
    ): Bill {
        $amount = $this->math->assertPositive((string) $data['amount']);
        $category = $this->transactionService->resolveCategoryInFamily($family, $data['category_id']);

        $defaultWalletId = null;
        if (! empty($data['default_wallet_id'])) {
            $wallet = $this->transactionService->resolveWalletInFamily($family, $data['default_wallet_id']);
            $defaultWalletId = $wallet->id;
        }

        return DB::transaction(function () use ($actor, $family, $data, $amount, $category, $defaultWalletId, $request): Bill {
            $bill = Bill::query()->create([
                'uuid' => $data['uuid'] ?? null,
                'family_id' => $family->id,
                'category_id' => $category->id,
                'default_wallet_id' => $defaultWalletId,
                'created_by_user_id' => $actor->id,
                'name' => trim((string) $data['name']),
                'amount' => $amount,
                'due_day' => (int) ($data['due_day'] ?? 1),
                'frequency' => (string) ($data['frequency'] ?? 'monthly'),
                'next_due_date' => $data['next_due_date'],
                'remind_days_before' => (int) ($data['remind_days_before'] ?? 3),
                'is_active' => (bool) ($data['is_active'] ?? true),
                'revision' => 1,
            ]);

            $this->auditLog->record(
                action: 'bill.created',
                auditable: $bill,
                user: $actor,
                family: $family,
                newValues: [
                    'name' => $bill->name,
                    'amount' => (string) $bill->amount,
                    'next_due_date' => $bill->next_due_date->toDateString(),
                ],
                request: $request
            );

            return $bill->load(['category', 'defaultWallet', 'createdBy']);
        });
    }

    public function paginateRecurringTransactions(Family $family, int $perPage = 20): LengthAwarePaginator
    {
        return RecurringTransaction::query()
            ->forFamily($family)
            ->with(['wallet', 'destinationWallet', 'category', 'createdBy'])
            ->orderByDesc('is_active')
            ->orderBy('next_run_date')
            ->orderByDesc('id')
            ->paginate($perPage);
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function createRecurringTransaction(
        User $actor,
        Family $family,
        array $data,
        ?Request $request = null
    ): RecurringTransaction {
        $type = TransactionType::from((string) $data['type']);
        $amount = $this->math->assertPositive((string) $data['amount']);
        $wallet = $this->transactionService->resolveWalletInFamily($family, $data['wallet_id']);

        $destWalletId = null;
        $categoryId = null;

        if ($type === TransactionType::TRANSFER) {
            if (empty($data['destination_wallet_id'])) {
                throw new BusinessRuleException(
                    message: 'Rekening tujuan wajib dipilih untuk transaksi berulang bertipe transfer.',
                    errorCode: 'DESTINATION_WALLET_REQUIRED',
                    statusCode: 422
                );
            }
            $destWallet = $this->transactionService->resolveWalletInFamily($family, $data['destination_wallet_id']);
            if ($destWallet->id === $wallet->id) {
                throw new BusinessRuleException(
                    message: 'Rekening asal dan tujuan transfer tidak boleh sama.',
                    errorCode: 'SAME_TRANSFER_WALLET',
                    statusCode: 422
                );
            }
            $destWalletId = $destWallet->id;
        } else {
            if (empty($data['category_id'])) {
                throw new BusinessRuleException(
                    message: 'Kategori wajib dipilih untuk transaksi berulang.',
                    errorCode: 'CATEGORY_REQUIRED',
                    statusCode: 422
                );
            }
            $category = $this->transactionService->resolveCategoryInFamily($family, $data['category_id']);
            $categoryId = $category->id;
        }

        return DB::transaction(function () use (
            $actor,
            $family,
            $data,
            $type,
            $amount,
            $wallet,
            $destWalletId,
            $categoryId,
            $request
        ): RecurringTransaction {
            $recurring = RecurringTransaction::query()->create([
                'uuid' => $data['uuid'] ?? null,
                'family_id' => $family->id,
                'wallet_id' => $wallet->id,
                'destination_wallet_id' => $destWalletId,
                'category_id' => $categoryId,
                'created_by_user_id' => $actor->id,
                'type' => $type->value,
                'visibility' => (string) ($data['visibility'] ?? TransactionVisibility::SHARED->value),
                'amount' => $amount,
                'frequency' => (string) ($data['frequency'] ?? 'monthly'),
                'next_run_date' => $data['next_run_date'],
                'description' => $data['description'] ?? null,
                'is_active' => (bool) ($data['is_active'] ?? true),
                'revision' => 1,
            ]);

            $this->auditLog->record(
                action: 'recurring_transaction.created',
                auditable: $recurring,
                user: $actor,
                family: $family,
                newValues: [
                    'type' => $recurring->type->value,
                    'amount' => (string) $recurring->amount,
                    'frequency' => $recurring->frequency,
                    'next_run_date' => $recurring->next_run_date->toDateString(),
                ],
                request: $request
            );

            return $recurring->load(['wallet', 'destinationWallet', 'category', 'createdBy']);
        });
    }

    public function findRecurringInFamilyOrFail(Family $family, string|int $identifier): RecurringTransaction
    {
        $query = RecurringTransaction::query()
            ->forFamily($family)
            ->with(['wallet', 'destinationWallet', 'category', 'createdBy']);

        $recurring = is_numeric($identifier) && ctype_digit((string) $identifier)
            ? $query->where('id', (int) $identifier)->first()
            : $query->where('uuid', (string) $identifier)->first();

        if ($recurring === null) {
            throw new BusinessRuleException(
                message: 'Jadwal transaksi berulang tidak ditemukan.',
                errorCode: 'RECURRING_NOT_FOUND',
                statusCode: 404
            );
        }

        return $recurring;
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function updateRecurringTransaction(
        User $actor,
        Family $family,
        RecurringTransaction $recurring,
        array $data,
        ?Request $request = null
    ): RecurringTransaction {
        return DB::transaction(function () use ($actor, $family, $recurring, $data, $request): RecurringTransaction {
            $oldValues = [
                'description' => $recurring->description,
                'amount' => (string) $recurring->amount,
                'frequency' => $recurring->frequency,
                'next_run_date' => $recurring->next_run_date?->toDateString(),
                'is_active' => $recurring->is_active,
            ];

            if (array_key_exists('wallet_id', $data) && $data['wallet_id'] !== null) {
                $wallet = $this->transactionService->resolveWalletInFamily($family, $data['wallet_id']);
                $recurring->wallet_id = $wallet->id;
            }
            if (array_key_exists('category_id', $data) && $data['category_id'] !== null) {
                $cat = $this->transactionService->resolveCategoryInFamily($family, $data['category_id']);
                $recurring->category_id = $cat->id;
            }
            if (array_key_exists('amount', $data)) {
                $recurring->amount = $this->math->assertPositive((string) $data['amount']);
            }
            if (array_key_exists('frequency', $data)) {
                $recurring->frequency = (string) $data['frequency'];
            }
            if (array_key_exists('next_run_date', $data)) {
                $recurring->next_run_date = $data['next_run_date'];
            }
            if (array_key_exists('description', $data)) {
                $recurring->description = $data['description'];
            }
            if (array_key_exists('is_active', $data)) {
                $recurring->is_active = (bool) $data['is_active'];
            }

            $recurring->revision = $recurring->revision + 1;
            $recurring->save();

            $this->auditLog->record(
                action: 'recurring_transaction.updated',
                auditable: $recurring,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                newValues: [
                    'description' => $recurring->description,
                    'amount' => (string) $recurring->amount,
                    'frequency' => $recurring->frequency,
                    'next_run_date' => $recurring->next_run_date?->toDateString(),
                    'is_active' => $recurring->is_active,
                ],
                request: $request
            );

            return $recurring->fresh(['wallet', 'destinationWallet', 'category', 'createdBy']);
        });
    }

    public function deleteRecurringTransaction(
        User $actor,
        Family $family,
        RecurringTransaction $recurring,
        ?Request $request = null
    ): void {
        DB::transaction(function () use ($actor, $family, $recurring, $request): void {
            $oldValues = [
                'description' => $recurring->description,
                'amount' => (string) $recurring->amount,
                'frequency' => $recurring->frequency,
            ];

            $recurring->delete();

            $this->auditLog->record(
                action: 'recurring_transaction.deleted',
                auditable: $recurring,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                request: $request
            );
        });
    }

    /**
     * Execute a due recurring transaction atomically, creating the real ledger Transaction
     * and advancing `next_run_date`.
     */
    public function executeRecurringTransaction(
        User $actor,
        Family $family,
        FamilyMember $member,
        RecurringTransaction $recurring,
        ?Request $request = null
    ): Transaction {
        return DB::transaction(function () use ($actor, $family, $member, $recurring, $request): Transaction {
            /** @var RecurringTransaction $lockedRecurring */
            $lockedRecurring = RecurringTransaction::query()
                ->whereKey($recurring->id)
                ->lockForUpdate()
                ->firstOrFail();

            $transaction = $this->transactionService->createTransaction(
                actor: $actor,
                family: $family,
                actorMembership: $member,
                data: [
                    'type' => $lockedRecurring->type->value,
                    'visibility' => $lockedRecurring->visibility->value,
                    'wallet_id' => $lockedRecurring->wallet_id,
                    'destination_wallet_id' => $lockedRecurring->destination_wallet_id,
                    'category_id' => $lockedRecurring->category_id,
                    'amount' => (string) $lockedRecurring->amount,
                    'transaction_date' => now(),
                    'description' => $lockedRecurring->description ?? 'Eksekusi Transaksi Berulang',
                ],
                request: $request
            );

            $currentNext = CarbonImmutable::parse($lockedRecurring->next_run_date);
            $advancedDate = match ($lockedRecurring->frequency) {
                'daily' => $currentNext->addDay(),
                'weekly' => $currentNext->addWeek(),
                'yearly' => $currentNext->addYear(),
                default => $currentNext->addMonthNoOverflow(),
            };

            $lockedRecurring->forceFill([
                'last_run_at' => now(),
                'next_run_date' => $advancedDate->toDateString(),
                'revision' => $lockedRecurring->revision + 1,
            ])->save();

            return $transaction;
        });
    }

    // =========================================================================
    // 4. NOTIFICATIONS
    // =========================================================================

    /**
     * @param  array<string, mixed>  $data
     */
    public function notifyFamilyMember(
        ?Family $family,
        User $user,
        string $type,
        string $title,
        string $body,
        array $data = []
    ): AppNotification {
        return AppNotification::query()->create([
            'family_id' => $family?->id,
            'user_id' => $user->id,
            'type' => $type,
            'title' => $title,
            'body' => $body,
            'data_json' => $data,
        ]);
    }
}
