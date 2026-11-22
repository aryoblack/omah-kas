<?php

declare(strict_types=1);

namespace App\Services;

use App\Enums\CategoryType;
use App\Enums\SyncAction;
use App\Enums\TransactionType;
use App\Exceptions\BusinessRuleException;
use App\Models\Budget;
use App\Models\BudgetDetail;
use App\Models\Category;
use App\Models\Device;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\SyncOperation;
use App\Models\Transaction;
use App\Models\User;
use Carbon\CarbonImmutable;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class BudgetService
{
    public function __construct(
        private readonly FinancialMathService $math,
        private readonly AuditLogService $auditLog
    ) {}

    /**
     * @param  array<string, mixed>  $filters
     */
    public function paginateForFamily(
        Family $family,
        array $filters = [],
        int $perPage = 15
    ): LengthAwarePaginator {
        $query = Budget::query()
            ->forFamily($family)
            ->with(['createdBy', 'details.category']);

        if (! empty($filters['period_year'])) {
            $query->where('period_year', (int) $filters['period_year']);
        }

        if (! empty($filters['period_month'])) {
            $query->where('period_month', (int) $filters['period_month']);
        }

        return $query
            ->orderByDesc('period_year')
            ->orderByDesc('period_month')
            ->orderByDesc('id')
            ->paginate($perPage);
    }

    public function findInFamilyOrFail(Family $family, string|int $identifier): Budget
    {
        $query = Budget::query()
            ->forFamily($family)
            ->with(['createdBy', 'details.category']);

        if (is_numeric($identifier) && ctype_digit((string) $identifier)) {
            $budget = $query->where('id', (int) $identifier)->first();
        } else {
            $budget = $query->where('uuid', (string) $identifier)->first();
        }

        if ($budget === null) {
            throw new BusinessRuleException(
                message: 'Anggaran tidak ditemukan di keluarga ini.',
                errorCode: 'BUDGET_NOT_FOUND',
                statusCode: 404
            );
        }

        return $budget;
    }

    /**
     * Create a new monthly budget with category details.
     *
     * @param  array<string, mixed>  $data
     */
    public function createBudget(
        User $actor,
        Family $family,
        array $data,
        ?Request $request = null
    ): Budget {
        $year = (int) $data['period_year'];
        $month = (int) $data['period_month'];

        $existing = Budget::withTrashed()
            ->where('family_id', $family->id)
            ->where('period_year', $year)
            ->where('period_month', $month)
            ->first();

        if ($existing !== null && ! $existing->trashed()) {
            throw new BusinessRuleException(
                message: "Anggaran untuk periode {$month}/{$year} sudah ada di keluarga ini.",
                errorCode: 'DUPLICATE_BUDGET_PERIOD',
                statusCode: 422
            );
        }

        $validatedDetails = $this->validateAndNormalizeDetails($family, $data['details'] ?? []);
        $detailsSum = $validatedDetails['total_details_amount'];

        $totalAmount = isset($data['total_amount']) && $data['total_amount'] !== null && $data['total_amount'] !== ''
            ? $this->math->assertPositive((string) $data['total_amount'])
            : $detailsSum;

        if ($this->math->compare($totalAmount, '0.00') <= 0) {
            throw new BusinessRuleException(
                message: 'Total anggaran harus lebih besar dari nol.',
                errorCode: 'INVALID_BUDGET_TOTAL',
                statusCode: 422
            );
        }

        if ($this->math->compare($detailsSum, $totalAmount) > 0) {
            throw new BusinessRuleException(
                message: 'Jumlah alokasi anggaran kategori tidak boleh melebihi total anggaran bulanan.',
                errorCode: 'BUDGET_DETAILS_EXCEED_TOTAL',
                statusCode: 422
            );
        }

        return DB::transaction(function () use (
            $actor,
            $family,
            $existing,
            $year,
            $month,
            $totalAmount,
            $validatedDetails,
            $data,
            $request
        ): Budget {
            if ($existing !== null && $existing->trashed()) {
                $existing->restore();
                $existing->fill([
                    'created_by_user_id' => $actor->id,
                    'name' => trim((string) ($data['name'] ?? "Anggaran {$month}/{$year}")),
                    'total_amount' => $totalAmount,
                    'notes' => $data['notes'] ?? null,
                    'revision' => $existing->revision + 1,
                ])->save();
                $budget = $existing;
            } else {
                $budget = Budget::query()->create([
                    'uuid' => $data['uuid'] ?? null,
                    'family_id' => $family->id,
                    'created_by_user_id' => $actor->id,
                    'name' => trim((string) ($data['name'] ?? "Anggaran {$month}/{$year}")),
                    'period_year' => $year,
                    'period_month' => $month,
                    'total_amount' => $totalAmount,
                    'notes' => $data['notes'] ?? null,
                    'revision' => 1,
                ]);
            }

            $this->syncBudgetDetails($family, $budget, $validatedDetails['items']);
            $this->recordSyncOperation($budget, $actor, SyncAction::UPSERT, $request);

            $this->auditLog->record(
                action: 'budget.created',
                auditable: $budget,
                user: $actor,
                family: $family,
                newValues: [
                    'period_year' => $budget->period_year,
                    'period_month' => $budget->period_month,
                    'total_amount' => (string) $budget->total_amount,
                    'details_count' => count($validatedDetails['items']),
                ],
                request: $request
            );

            return $budget->load(['createdBy', 'details.category']);
        });
    }

    /**
     * Update an existing monthly budget and its category details.
     *
     * @param  array<string, mixed>  $data
     */
    public function updateBudget(
        User $actor,
        Family $family,
        Budget $budget,
        array $data,
        ?Request $request = null
    ): Budget {
        $hasDetailsInput = array_key_exists('details', $data) && is_array($data['details']);

        $validatedDetails = $hasDetailsInput
            ? $this->validateAndNormalizeDetails($family, $data['details'])
            : null;

        $detailsSum = $validatedDetails !== null
            ? $validatedDetails['total_details_amount']
            : $this->math->normalize((string) ($budget->details()->sum('amount') ?? '0.00'));

        if (isset($data['total_amount']) && $data['total_amount'] !== null && $data['total_amount'] !== '') {
            $totalAmount = $this->math->assertPositive((string) $data['total_amount']);
        } elseif ($validatedDetails !== null && $this->math->compare($detailsSum, (string) $budget->total_amount) > 0) {
            $totalAmount = $detailsSum;
        } else {
            $totalAmount = $this->math->normalize((string) $budget->total_amount);
        }

        if ($this->math->compare($detailsSum, $totalAmount) > 0) {
            throw new BusinessRuleException(
                message: 'Jumlah alokasi anggaran kategori tidak boleh melebihi total anggaran bulanan.',
                errorCode: 'BUDGET_DETAILS_EXCEED_TOTAL',
                statusCode: 422
            );
        }

        return DB::transaction(function () use (
            $actor,
            $family,
            $budget,
            $totalAmount,
            $validatedDetails,
            $data,
            $request
        ): Budget {
            $oldValues = [
                'name' => $budget->name,
                'total_amount' => (string) $budget->total_amount,
                'notes' => $budget->notes,
            ];

            if (isset($data['name'])) {
                $budget->name = trim((string) $data['name']);
            }
            if (array_key_exists('notes', $data)) {
                $budget->notes = $data['notes'];
            }

            $budget->total_amount = $totalAmount;
            $budget->revision = $budget->revision + 1;
            $budget->save();

            if ($validatedDetails !== null) {
                $this->syncBudgetDetails($family, $budget, $validatedDetails['items']);
            }

            $this->recordSyncOperation($budget, $actor, SyncAction::UPSERT, $request);

            $this->auditLog->record(
                action: 'budget.updated',
                auditable: $budget,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                newValues: [
                    'name' => $budget->name,
                    'total_amount' => (string) $budget->total_amount,
                    'notes' => $budget->notes,
                ],
                request: $request
            );

            return $budget->fresh(['createdBy', 'details.category']);
        });
    }

    public function deleteBudget(
        User $actor,
        Family $family,
        Budget $budget,
        ?Request $request = null
    ): void {
        DB::transaction(function () use ($actor, $family, $budget, $request): void {
            BudgetDetail::query()
                ->where('budget_id', $budget->id)
                ->delete();

            $budget->revision = $budget->revision + 1;
            $budget->save();
            $budget->delete();

            $this->recordSyncOperation($budget, $actor, SyncAction::DELETE, $request);

            $this->auditLog->record(
                action: 'budget.deleted',
                auditable: $budget,
                user: $actor,
                family: $family,
                oldValues: [
                    'period_year' => $budget->period_year,
                    'period_month' => $budget->period_month,
                    'total_amount' => (string) $budget->total_amount,
                ],
                request: $request
            );
        });
    }

    /**
     * Copy a budget and its category details from a previous period into a target year/month.
     *
     * @param  array<string, mixed>  $data
     */
    public function copyFromPreviousPeriod(
        User $actor,
        Family $family,
        array $data,
        ?Request $request = null
    ): Budget {
        $targetYear = (int) $data['target_year'];
        $targetMonth = (int) $data['target_month'];

        $alreadyExists = Budget::query()
            ->where('family_id', $family->id)
            ->where('period_year', $targetYear)
            ->where('period_month', $targetMonth)
            ->exists();

        if ($alreadyExists) {
            throw new BusinessRuleException(
                message: "Anggaran untuk periode tujuan {$targetMonth}/{$targetYear} sudah tersedia.",
                errorCode: 'DUPLICATE_BUDGET_PERIOD',
                statusCode: 422
            );
        }

        if (! empty($data['source_year']) && ! empty($data['source_month'])) {
            $sourceYear = (int) $data['source_year'];
            $sourceMonth = (int) $data['source_month'];

            $sourceBudget = Budget::query()
                ->forFamily($family)
                ->where('period_year', $sourceYear)
                ->where('period_month', $sourceMonth)
                ->with('details')
                ->first();
        } else {
            // Find the most recent previous budget before target period
            $targetPeriodKey = ($targetYear * 100) + $targetMonth;
            $sourceBudget = Budget::query()
                ->forFamily($family)
                ->whereRaw('(period_year * 100 + period_month) < ?', [$targetPeriodKey])
                ->orderByDesc('period_year')
                ->orderByDesc('period_month')
                ->with('details')
                ->first();
        }

        if ($sourceBudget === null) {
            throw new BusinessRuleException(
                message: 'Tidak ditemukan anggaran periode sebelumnya untuk disalin.',
                errorCode: 'SOURCE_BUDGET_NOT_FOUND',
                statusCode: 404
            );
        }

        $detailsPayload = [];
        foreach ($sourceBudget->details as $detail) {
            $detailsPayload[] = [
                'category_id' => $detail->category_id,
                'amount' => (string) $detail->amount,
                'alert_threshold_percent' => $detail->alert_threshold_percent,
            ];
        }

        $created = $this->createBudget(
            actor: $actor,
            family: $family,
            data: [
                'name' => $data['name'] ?? "Anggaran {$targetMonth}/{$targetYear}",
                'period_year' => $targetYear,
                'period_month' => $targetMonth,
                'total_amount' => (string) $sourceBudget->total_amount,
                'notes' => $data['notes'] ?? $sourceBudget->notes,
                'details' => $detailsPayload,
            ],
            request: $request
        );

        $this->auditLog->record(
            action: 'budget.copied_from_previous',
            auditable: $created,
            user: $actor,
            family: $family,
            newValues: [
                'source_budget_id' => $sourceBudget->id,
                'source_period' => "{$sourceBudget->period_month}/{$sourceBudget->period_year}",
                'target_period' => "{$targetMonth}/{$targetYear}",
            ],
            request: $request
        );

        return $created;
    }

    /**
     * Calculate comprehensive budget progress, category utilization, remaining amounts,
     * unbudgeted expenses, and alert threshold statuses (`normal`, `warning`, `exceeded`).
     *
     * Strict Business Rule:
     * - ONLY valid (non-deleted) `expense` transactions within the budget month are counted.
     * - `income` and `transfer` transactions are NEVER counted as budget expenses.
     * - Visibility rules (`shared` vs `private`) are strictly enforced for the requesting member.
     *
     * @return array<string, mixed>
     */
    public function calculateBudgetProgress(
        Family $family,
        FamilyMember $member,
        Budget $budget
    ): array {
        $tz = $family->timezone ?: config('app.timezone', 'Asia/Jakarta');
        $startOfMonth = CarbonImmutable::create($budget->period_year, $budget->period_month, 1, 0, 0, 0, $tz)->startOfMonth();
        $endOfMonth = $startOfMonth->endOfMonth();

        // Single-pass SQL aggregation of actual expenses per category in the budget period
        $expenseByCategory = Transaction::query()
            ->forFamily($family)
            ->visibleToMember($member)
            ->where('type', TransactionType::EXPENSE->value)
            ->whereBetween('transaction_date', [
                $startOfMonth->toDateTimeString(),
                $endOfMonth->toDateTimeString(),
            ])
            ->selectRaw('
                category_id,
                COALESCE(SUM(amount), 0) as actual_spent,
                COUNT(*) as transactions_count
            ')
            ->groupBy('category_id')
            ->get()
            ->keyBy('category_id');

        $budget->loadMissing(['details.category']);

        $totalBudgetedAmount = $this->math->normalize((string) $budget->total_amount);
        $allocatedCategoriesSum = '0.00';
        $budgetedCategoriesSpentSum = '0.00';

        $categoryItems = [];
        $budgetedCategoryIds = [];
        $alerts = [];

        foreach ($budget->details as $detail) {
            $catId = (int) $detail->category_id;
            $budgetedCategoryIds[] = $catId;

            $catBudgeted = $this->math->normalize((string) $detail->amount);
            $allocatedCategoriesSum = $this->math->add($allocatedCategoriesSum, $catBudgeted);

            $agg = $expenseByCategory->get($catId);
            $actualSpent = $this->math->normalize((string) ($agg->actual_spent ?? '0.00'));
            $txCount = (int) ($agg->transactions_count ?? 0);

            $budgetedCategoriesSpentSum = $this->math->add($budgetedCategoriesSpentSum, $actualSpent);

            $remaining = $this->math->subtract($catBudgeted, $actualSpent);
            $utilizationPercent = $this->math->percentage($actualSpent, $catBudgeted);
            $threshold = (int) $detail->alert_threshold_percent;

            $alertStatus = $this->resolveAlertStatus($actualSpent, $catBudgeted, $utilizationPercent, $threshold);

            $itemPayload = [
                'budget_detail_id' => $detail->id,
                'budget_detail_uuid' => $detail->uuid,
                'category_id' => $catId,
                'category_uuid' => $detail->category?->uuid,
                'category_name' => $detail->category?->name,
                'category_icon' => $detail->category?->icon,
                'category_color' => $detail->category?->color,
                'budgeted_amount' => $catBudgeted,
                'actual_spent' => $actualSpent,
                'remaining_amount' => $remaining,
                'utilization_percent' => $utilizationPercent,
                'alert_threshold_percent' => $threshold,
                'alert_status' => $alertStatus,
                'is_warning_triggered' => in_array($alertStatus, ['warning', 'exceeded'], true),
                'is_over_budget' => $alertStatus === 'exceeded',
                'transactions_count' => $txCount,
            ];

            $categoryItems[] = $itemPayload;

            if ($itemPayload['is_warning_triggered']) {
                $alerts[] = [
                    'category_id' => $catId,
                    'category_name' => $detail->category?->name,
                    'alert_status' => $alertStatus,
                    'utilization_percent' => $utilizationPercent,
                    'alert_threshold_percent' => $threshold,
                    'budgeted_amount' => $catBudgeted,
                    'actual_spent' => $actualSpent,
                    'remaining_amount' => $remaining,
                ];
            }
        }

        // Calculate expenses in categories that were NOT explicitly included in budget_details
        $unbudgetedSpent = '0.00';
        foreach ($expenseByCategory as $catId => $agg) {
            if (! in_array((int) $catId, $budgetedCategoryIds, true)) {
                $unbudgetedSpent = $this->math->add($unbudgetedSpent, (string) $agg->actual_spent);
            }
        }

        $totalActualSpent = $this->math->add($budgetedCategoriesSpentSum, $unbudgetedSpent);
        $totalRemaining = $this->math->subtract($totalBudgetedAmount, $totalActualSpent);
        $unallocatedBudget = $this->math->subtract($totalBudgetedAmount, $allocatedCategoriesSum);
        $overallUtilizationPercent = $this->math->percentage($totalActualSpent, $totalBudgetedAmount);
        $overallAlertStatus = $this->resolveAlertStatus($totalActualSpent, $totalBudgetedAmount, $overallUtilizationPercent, 80);

        return [
            'budget_id' => $budget->id,
            'budget_uuid' => $budget->uuid,
            'name' => $budget->name,
            'period_year' => $budget->period_year,
            'period_month' => $budget->period_month,
            'date_from' => $startOfMonth->toDateTimeString(),
            'date_to' => $endOfMonth->toDateTimeString(),
            'currency_code' => $family->currency_code,
            'total_budgeted_amount' => $totalBudgetedAmount,
            'allocated_categories_amount' => $allocatedCategoriesSum,
            'unallocated_budget_amount' => $unallocatedBudget,
            'budgeted_categories_spent' => $budgetedCategoriesSpentSum,
            'unbudgeted_categories_spent' => $unbudgetedSpent,
            'total_actual_spent' => $totalActualSpent,
            'total_remaining_amount' => $totalRemaining,
            'overall_utilization_percent' => $overallUtilizationPercent,
            'overall_alert_status' => $overallAlertStatus,
            'is_over_budget' => $overallAlertStatus === 'exceeded',
            'categories' => $categoryItems,
            'alerts' => $alerts,
        ];
    }

    /**
     * @param  array<int, array<string, mixed>>  $rawDetails
     * @return array{
     *     total_details_amount: string,
     *     items: array<int, array{category_id: int, amount: string, alert_threshold_percent: int}>
     * }
     */
    private function validateAndNormalizeDetails(Family $family, array $rawDetails): array
    {
        $seenCategoryIds = [];
        $items = [];
        $totalDetailsAmount = '0.00';

        foreach ($rawDetails as $detail) {
            $catIdentifier = $detail['category_id'] ?? $detail['category_uuid'] ?? null;
            if ($catIdentifier === null) {
                throw new BusinessRuleException(
                    message: 'Setiap rincian anggaran wajib mencantumkan kategori.',
                    errorCode: 'BUDGET_CATEGORY_REQUIRED',
                    statusCode: 422
                );
            }

            $category = $this->resolveExpenseCategoryInFamily($family, $catIdentifier);

            if (in_array($category->id, $seenCategoryIds, true)) {
                throw new BusinessRuleException(
                    message: "Kategori [{$category->name}] diduplikasi dalam rincian anggaran yang sama.",
                    errorCode: 'DUPLICATE_BUDGET_CATEGORY',
                    statusCode: 422
                );
            }

            $seenCategoryIds[] = $category->id;
            $amount = $this->math->assertPositive((string) ($detail['amount'] ?? '0'));
            $threshold = isset($detail['alert_threshold_percent'])
                ? (int) $detail['alert_threshold_percent']
                : 80;

            if ($threshold < 1 || $threshold > 100) {
                throw new BusinessRuleException(
                    message: 'Ambang batas peringatan anggaran (alert_threshold_percent) harus di antara 1 hingga 100%.',
                    errorCode: 'INVALID_ALERT_THRESHOLD',
                    statusCode: 422
                );
            }

            $totalDetailsAmount = $this->math->add($totalDetailsAmount, $amount);

            $items[] = [
                'category_id' => $category->id,
                'amount' => $amount,
                'alert_threshold_percent' => $threshold,
            ];
        }

        return [
            'total_details_amount' => $totalDetailsAmount,
            'items' => $items,
        ];
    }

    /**
     * @param  array<int, array{category_id: int, amount: string, alert_threshold_percent: int}>  $items
     */
    private function syncBudgetDetails(Family $family, Budget $budget, array $items): void
    {
        $incomingCategoryIds = array_column($items, 'category_id');

        if ($incomingCategoryIds === []) {
            BudgetDetail::query()->where('budget_id', $budget->id)->delete();

            return;
        }

        // Soft-delete details removed from the budget
        BudgetDetail::query()
            ->where('budget_id', $budget->id)
            ->whereNotIn('category_id', $incomingCategoryIds)
            ->delete();

        foreach ($items as $item) {
            $existingDetail = BudgetDetail::withTrashed()
                ->where('budget_id', $budget->id)
                ->where('category_id', $item['category_id'])
                ->first();

            if ($existingDetail !== null) {
                if ($existingDetail->trashed()) {
                    $existingDetail->restore();
                }

                $existingDetail->update([
                    'family_id' => $family->id,
                    'amount' => $item['amount'],
                    'alert_threshold_percent' => $item['alert_threshold_percent'],
                    'revision' => $existingDetail->revision + 1,
                ]);
            } else {
                BudgetDetail::query()->create([
                    'family_id' => $family->id,
                    'budget_id' => $budget->id,
                    'category_id' => $item['category_id'],
                    'amount' => $item['amount'],
                    'alert_threshold_percent' => $item['alert_threshold_percent'],
                    'revision' => 1,
                ]);
            }
        }
    }

    private function resolveExpenseCategoryInFamily(Family $family, string|int $identifier): Category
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
                message: 'Kategori anggaran tidak ditemukan di keluarga ini.',
                errorCode: 'CATEGORY_NOT_IN_FAMILY',
                statusCode: 422
            );
        }

        if ($category->type !== CategoryType::EXPENSE) {
            throw new BusinessRuleException(
                message: "Kategori [{$category->name}] bertipe pemasukan (income). Anggaran hanya dapat dialokasikan untuk kategori pengeluaran (expense).",
                errorCode: 'BUDGET_REQUIRES_EXPENSE_CATEGORY',
                statusCode: 422
            );
        }

        return $category;
    }

    private function resolveAlertStatus(
        string $actualSpent,
        string $budgetedAmount,
        string $utilizationPercent,
        int $thresholdPercent
    ): string {
        if ($this->math->compare($budgetedAmount, '0.00') <= 0) {
            return 'normal';
        }

        if ($this->math->compare($actualSpent, $budgetedAmount) > 0) {
            return 'exceeded';
        }

        if ($this->math->compare($utilizationPercent, (string) $thresholdPercent) >= 0) {
            return 'warning';
        }

        return 'normal';
    }

    private function recordSyncOperation(
        Budget $budget,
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
            'family_id' => $budget->family_id,
            'user_id' => $actor->id,
            'device_id' => $deviceId,
            'entity_type' => 'budget',
            'entity_uuid' => $budget->uuid,
            'visibility' => 'shared',
            'owner_user_id' => $actor->id,
            'action' => $action->value,
            'entity_revision' => $budget->revision,
            'payload' => [
                'id' => $budget->id,
                'uuid' => $budget->uuid,
                'family_id' => $budget->family_id,
                'name' => $budget->name,
                'period_year' => $budget->period_year,
                'period_month' => $budget->period_month,
                'total_amount' => (string) $budget->total_amount,
                'notes' => $budget->notes,
                'revision' => $budget->revision,
                'deleted_at' => $budget->deleted_at?->toIso8601String(),
            ],
            'created_at' => now(),
        ]);
    }
}
