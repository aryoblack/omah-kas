<?php

declare(strict_types=1);

namespace App\Services;

use App\Enums\TransactionType;
use App\Http\Resources\Api\V1\TransactionResource;
use App\Models\Budget;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\SavingsGoal;
use App\Models\SyncOperation;
use App\Models\Transaction;
use App\Models\Wallet;
use Carbon\CarbonImmutable;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Support\Facades\DB;

class ReportService
{
    public function __construct(
        private readonly FinancialMathService $math
    ) {}

    /**
     * Resolve period filter into [start, end, period_label, year, month].
     *
     * @param  array<string, mixed>  $filters
     * @return array{
     *     period: string,
     *     date_from: string,
     *     date_to: string,
     *     year: int,
     *     month: int
     * }
     */
    public function resolvePeriod(Family $family, array $filters = []): array
    {
        $tz = $family->timezone ?: config('app.timezone', 'Asia/Jakarta');
        $now = CarbonImmutable::now($tz);

        $period = (string) ($filters['period'] ?? 'this_month');

        if (! empty($filters['date_from']) && ! empty($filters['date_to'])) {
            $start = CarbonImmutable::parse((string) $filters['date_from'], $tz)->startOfDay();
            $end = CarbonImmutable::parse((string) $filters['date_to'], $tz)->endOfDay();
            $period = 'custom';
        } elseif (! empty($filters['year']) && ! empty($filters['month'])) {
            $start = CarbonImmutable::create((int) $filters['year'], (int) $filters['month'], 1, 0, 0, 0, $tz)->startOfMonth();
            $end = $start->endOfMonth();
            $period = 'custom';
        } else {
            [$start, $end] = match ($period) {
                'today' => [$now->startOfDay(), $now->endOfDay()],
                'this_week' => [$now->startOfWeek(), $now->endOfWeek()],
                'last_month' => [$now->subMonthNoOverflow()->startOfMonth(), $now->subMonthNoOverflow()->endOfMonth()],
                'this_year' => [$now->startOfYear(), $now->endOfYear()],
                default => [$now->startOfMonth(), $now->endOfMonth()],
            };
        }

        return [
            'period' => $period,
            'date_from' => $start->toDateTimeString(),
            'date_to' => $end->toDateTimeString(),
            'year' => $start->year,
            'month' => $start->month,
        ];
    }

    /**
     * Build the full executive Dashboard summary payload.
     *
     * @param  array<string, mixed>  $filters
     * @return array<string, mixed>
     */
    public function getDashboardSummary(
        Family $family,
        FamilyMember $member,
        array $filters = []
    ): array {
        $resolvedPeriod = $this->resolvePeriod($family, $filters);
        $walletSummary = $this->getWalletBalancesSummary($family, $member);
        $reportSummary = $this->getFinancialSummary($family, $member, $filters);
        $budgetSummary = $this->getPeriodBudgetProgress($family, $member, $resolvedPeriod['year'], $resolvedPeriod['month'], $resolvedPeriod);
        $savingsSummary = $this->getSavingsProgressSummary($family);
        $categoryBreakdown = $this->getCategoryBreakdown($family, $member, array_merge($filters, ['type' => 'expense']));

        $recentLimit = min(max((int) ($filters['recent_limit'] ?? 10), 1), 50);
        $recentTransactions = $this->baseAuthorizedTransactionQuery($family, $member, $filters, applyDateFilter: false)
            ->with(['wallet', 'destinationWallet', 'category', 'createdBy', 'owner'])
            ->orderByDesc('transaction_date')
            ->orderByDesc('id')
            ->limit($recentLimit)
            ->get();

        $latestCursor = (int) (SyncOperation::query()->where('family_id', $family->id)->max('id') ?? 0);

        return [
            'family' => [
                'id' => $family->id,
                'uuid' => $family->uuid,
                'name' => $family->name,
                'currency_code' => $family->currency_code,
                'timezone' => $family->timezone,
            ],
            'period' => $resolvedPeriod,
            'total_balance' => $walletSummary['total_included_balance'],
            'total_all_wallets_balance' => $walletSummary['total_all_balance'],
            'income' => $reportSummary['total_income'],
            'expense' => $reportSummary['total_expense'],
            'net_cashflow' => $reportSummary['net_cashflow'],
            'transfer_volume' => $reportSummary['transfer_volume'],
            'savings_rate_percent' => $reportSummary['savings_rate_percent'],
            'budget_progress' => $budgetSummary,
            'savings_progress' => $savingsSummary,
            'wallets' => $walletSummary['wallets'],
            'expense_categories' => $categoryBreakdown['categories'],
            'recent_transactions' => TransactionResource::collection($recentTransactions)->resolve(),
            'sync_status' => [
                'latest_server_cursor' => $latestCursor,
                'checked_at' => now()->toIso8601String(),
            ],
        ];
    }

    /**
     * Get aggregated financial summary (Income, Expense, Net Cashflow, Transfer Volume, Transaction Counts).
     * Strict rule: Transfers are NEVER counted as income or expense.
     *
     * @param  array<string, mixed>  $filters
     * @return array<string, mixed>
     */
    public function getFinancialSummary(
        Family $family,
        FamilyMember $member,
        array $filters = []
    ): array {
        $resolvedPeriod = $this->resolvePeriod($family, $filters);
        $walletSummary = $this->getWalletBalancesSummary($family, $member);

        $aggregates = $this->baseAuthorizedTransactionQuery($family, $member, $filters)
            ->selectRaw("
                COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0) as total_income,
                COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0) as total_expense,
                COALESCE(SUM(CASE WHEN type = 'transfer' THEN amount ELSE 0 END), 0) as transfer_volume,
                SUM(CASE WHEN type = 'income' THEN 1 ELSE 0 END) as income_count,
                SUM(CASE WHEN type = 'expense' THEN 1 ELSE 0 END) as expense_count,
                SUM(CASE WHEN type = 'transfer' THEN 1 ELSE 0 END) as transfer_count
            ")
            ->first();

        $totalIncome = $this->math->normalize((string) ($aggregates->total_income ?? '0.00'));
        $totalExpense = $this->math->normalize((string) ($aggregates->total_expense ?? '0.00'));
        $transferVolume = $this->math->normalize((string) ($aggregates->transfer_volume ?? '0.00'));
        $netCashflow = $this->math->subtract($totalIncome, $totalExpense);

        $savingsRate = '0.00';
        if ($this->math->compare($totalIncome, '0.00') > 0 && $this->math->compare($netCashflow, '0.00') > 0) {
            $savingsRate = $this->math->percentage($netCashflow, $totalIncome);
        }

        return [
            'period' => $resolvedPeriod,
            'currency_code' => $family->currency_code,
            'total_balance' => $walletSummary['total_included_balance'],
            'total_income' => $totalIncome,
            'total_expense' => $totalExpense,
            'net_cashflow' => $netCashflow,
            'transfer_volume' => $transferVolume,
            'savings_rate_percent' => $savingsRate,
            'counts' => [
                'income' => (int) ($aggregates->income_count ?? 0),
                'expense' => (int) ($aggregates->expense_count ?? 0),
                'transfer' => (int) ($aggregates->transfer_count ?? 0),
            ],
        ];
    }

    /**
     * Get time-series Cashflow / Income vs Expense report grouped by day or month.
     * Strict rule: Transfers are excluded from income and expense series.
     *
     * @param  array<string, mixed>  $filters
     * @return array<string, mixed>
     */
    public function getCashflowSeries(
        Family $family,
        FamilyMember $member,
        array $filters = []
    ): array {
        $resolvedPeriod = $this->resolvePeriod($family, $filters);
        $groupBy = (string) ($filters['group_by'] ?? ($resolvedPeriod['period'] === 'this_year' ? 'month' : 'day'));
        $dateFormat = $groupBy === 'month' ? '%Y-%m' : '%Y-%m-%d';

        $rows = $this->baseAuthorizedTransactionQuery($family, $member, $filters)
            ->whereIn('type', [TransactionType::INCOME->value, TransactionType::EXPENSE->value])
            ->selectRaw("
                DATE_FORMAT(transaction_date, '{$dateFormat}') as period_bucket,
                COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0) as income,
                COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0) as expense,
                COUNT(*) as transactions_count
            ")
            ->groupBy(DB::raw("DATE_FORMAT(transaction_date, '{$dateFormat}')"))
            ->orderBy('period_bucket')
            ->get();

        $totalIncome = '0.00';
        $totalExpense = '0.00';
        $series = [];

        foreach ($rows as $row) {
            $income = $this->math->normalize((string) $row->income);
            $expense = $this->math->normalize((string) $row->expense);
            $net = $this->math->subtract($income, $expense);

            $totalIncome = $this->math->add($totalIncome, $income);
            $totalExpense = $this->math->add($totalExpense, $expense);

            $series[] = [
                'bucket' => (string) $row->period_bucket,
                'income' => $income,
                'expense' => $expense,
                'net_cashflow' => $net,
                'transactions_count' => (int) $row->transactions_count,
            ];
        }

        return [
            'period' => $resolvedPeriod,
            'group_by' => $groupBy,
            'currency_code' => $family->currency_code,
            'total_income' => $totalIncome,
            'total_expense' => $totalExpense,
            'net_cashflow' => $this->math->subtract($totalIncome, $totalExpense),
            'series' => $series,
        ];
    }

    /**
     * Get category breakdown report (defaults to expense categories for dashboard, or filtered by type).
     *
     * @param  array<string, mixed>  $filters
     * @return array<string, mixed>
     */
    public function getCategoryBreakdown(
        Family $family,
        FamilyMember $member,
        array $filters = []
    ): array {
        $resolvedPeriod = $this->resolvePeriod($family, $filters);
        $targetType = (string) ($filters['type'] ?? TransactionType::EXPENSE->value);

        $rows = $this->baseAuthorizedTransactionQuery($family, $member, $filters)
            ->join('categories', 'transactions.category_id', '=', 'categories.id')
            ->where('transactions.type', $targetType)
            ->selectRaw('
                categories.id as category_id,
                categories.uuid as category_uuid,
                categories.name as category_name,
                categories.type as category_type,
                categories.icon as category_icon,
                categories.color as category_color,
                COALESCE(SUM(transactions.amount), 0) as total_amount,
                COUNT(transactions.id) as transactions_count
            ')
            ->groupBy(
                'categories.id',
                'categories.uuid',
                'categories.name',
                'categories.type',
                'categories.icon',
                'categories.color'
            )
            ->orderByDesc('total_amount')
            ->get();

        $grandTotal = '0.00';
        foreach ($rows as $row) {
            $grandTotal = $this->math->add($grandTotal, (string) $row->total_amount);
        }

        $items = [];
        foreach ($rows as $row) {
            $amount = $this->math->normalize((string) $row->total_amount);
            $items[] = [
                'category_id' => (int) $row->category_id,
                'category_uuid' => (string) $row->category_uuid,
                'name' => (string) $row->category_name,
                'type' => (string) $row->category_type,
                'icon' => $row->category_icon,
                'color' => $row->category_color,
                'total_amount' => $amount,
                'percentage' => $this->math->percentage($amount, $grandTotal),
                'transactions_count' => (int) $row->transactions_count,
            ];
        }

        return [
            'period' => $resolvedPeriod,
            'type' => $targetType,
            'currency_code' => $family->currency_code,
            'grand_total' => $grandTotal,
            'categories' => $items,
        ];
    }

    /**
     * Get wallet balances report respecting private wallet visibility and is_excluded_from_total.
     *
     * @return array{
     *     currency_code: string,
     *     total_included_balance: string,
     *     total_excluded_balance: string,
     *     total_all_balance: string,
     *     wallets: array<int, array<string, mixed>>
     * }
     */
    public function getWalletBalancesSummary(Family $family, FamilyMember $member): array
    {
        $wallets = Wallet::query()
            ->forFamily($family)
            ->visibleToMember($member)
            ->where('is_archived', false)
            ->orderBy('name')
            ->orderBy('id')
            ->get();

        $totalIncluded = '0.00';
        $totalExcluded = '0.00';

        foreach ($wallets as $wallet) {
            $balance = $this->math->normalize((string) $wallet->cached_balance);
            if ($wallet->is_excluded_from_total) {
                $totalExcluded = $this->math->add($totalExcluded, $balance);
            } else {
                $totalIncluded = $this->math->add($totalIncluded, $balance);
            }
        }

        $totalAll = $this->math->add($totalIncluded, $totalExcluded);

        $walletItems = [];
        foreach ($wallets as $wallet) {
            $balance = $this->math->normalize((string) $wallet->cached_balance);
            $walletItems[] = [
                'id' => $wallet->id,
                'uuid' => $wallet->uuid,
                'name' => $wallet->name,
                'type' => $wallet->type->value,
                'type_label' => $wallet->type->label(),
                'visibility' => $wallet->visibility->value,
                'currency_code' => $wallet->currency_code,
                'initial_balance' => $this->math->normalize((string) $wallet->initial_balance),
                'cached_balance' => $balance,
                'is_excluded_from_total' => $wallet->is_excluded_from_total,
                'share_percent' => $this->math->compare($totalAll, '0.00') > 0
                    ? $this->math->percentage(max(0, (float) $balance) > 0 ? $balance : '0.00', $totalAll)
                    : '0.00',
            ];
        }

        return [
            'currency_code' => $family->currency_code,
            'total_included_balance' => $totalIncluded,
            'total_excluded_balance' => $totalExcluded,
            'total_all_balance' => $totalAll,
            'wallets' => $walletItems,
        ];
    }

    /**
     * Get per-family-member income, expense, and net contribution report.
     * Strictly respects private transaction visibility.
     *
     * @param  array<string, mixed>  $filters
     * @return array<string, mixed>
     */
    public function getMemberBreakdown(
        Family $family,
        FamilyMember $member,
        array $filters = []
    ): array {
        $resolvedPeriod = $this->resolvePeriod($family, $filters);

        $txAggregates = $this->baseAuthorizedTransactionQuery($family, $member, $filters)
            ->selectRaw("
                owner_user_id,
                COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0) as total_income,
                COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0) as total_expense,
                SUM(CASE WHEN type = 'income' THEN 1 ELSE 0 END) as income_count,
                SUM(CASE WHEN type = 'expense' THEN 1 ELSE 0 END) as expense_count
            ")
            ->groupBy('owner_user_id')
            ->get()
            ->keyBy('owner_user_id');

        $familyMembers = FamilyMember::query()
            ->where('family_id', $family->id)
            ->where('status', 'active')
            ->with('user')
            ->orderBy('id')
            ->get();

        $memberItems = [];
        foreach ($familyMembers as $famMember) {
            $agg = $txAggregates->get($famMember->user_id);
            $income = $this->math->normalize((string) ($agg->total_income ?? '0.00'));
            $expense = $this->math->normalize((string) ($agg->total_expense ?? '0.00'));

            $memberItems[] = [
                'member_id' => $famMember->id,
                'member_uuid' => $famMember->uuid,
                'user_id' => $famMember->user_id,
                'user_uuid' => $famMember->user?->uuid,
                'name' => $famMember->user?->name,
                'role_slug' => $famMember->role_slug,
                'total_income' => $income,
                'total_expense' => $expense,
                'net_cashflow' => $this->math->subtract($income, $expense),
                'income_count' => (int) ($agg->income_count ?? 0),
                'expense_count' => (int) ($agg->expense_count ?? 0),
            ];
        }

        return [
            'period' => $resolvedPeriod,
            'currency_code' => $family->currency_code,
            'members' => $memberItems,
        ];
    }

    /**
     * Build baseline authorized transaction query with period and attribute filters.
     *
     * @param  array<string, mixed>  $filters
     */
    private function baseAuthorizedTransactionQuery(
        Family $family,
        FamilyMember $member,
        array $filters = [],
        bool $applyDateFilter = true
    ): Builder {
        $query = Transaction::query()
            ->forFamily($family)
            ->visibleToMember($member);

        if ($applyDateFilter) {
            $resolvedPeriod = $this->resolvePeriod($family, $filters);
            $query->whereBetween('transactions.transaction_date', [
                $resolvedPeriod['date_from'],
                $resolvedPeriod['date_to'],
            ]);
        }

        if (! empty($filters['visibility'])) {
            $query->where('transactions.visibility', (string) $filters['visibility']);
        }

        if (! empty($filters['wallet_id'])) {
            $walletIdentifier = $filters['wallet_id'];
            $walletId = is_numeric($walletIdentifier) && ctype_digit((string) $walletIdentifier)
                ? (int) $walletIdentifier
                : Wallet::query()->where('family_id', $family->id)->where('uuid', (string) $walletIdentifier)->value('id');

            $query->where(function ($q) use ($walletId): void {
                $q->where('transactions.wallet_id', $walletId)
                    ->orWhere('transactions.destination_wallet_id', $walletId);
            });
        }

        if (! empty($filters['category_id'])) {
            $catIdentifier = $filters['category_id'];
            $categoryId = is_numeric($catIdentifier) && ctype_digit((string) $catIdentifier)
                ? (int) $catIdentifier
                : DB::table('categories')->where('uuid', (string) $catIdentifier)->value('id');

            $query->where('transactions.category_id', $categoryId);
        }

        if (! empty($filters['member_user_id'])) {
            $query->where('transactions.owner_user_id', (int) $filters['member_user_id']);
        }

        return $query;
    }

    /**
     * @param  array{date_from: string, date_to: string}  $resolvedPeriod
     * @return array<string, mixed>
     */
    private function getPeriodBudgetProgress(
        Family $family,
        FamilyMember $member,
        int $year,
        int $month,
        array $resolvedPeriod
    ): array {
        $budget = Budget::query()
            ->where('family_id', $family->id)
            ->where('period_year', $year)
            ->where('period_month', $month)
            ->first();

        $totalSpentRaw = Transaction::query()
            ->forFamily($family)
            ->visibleToMember($member)
            ->where('type', TransactionType::EXPENSE->value)
            ->whereBetween('transaction_date', [$resolvedPeriod['date_from'], $resolvedPeriod['date_to']])
            ->sum('amount');

        $totalSpent = $this->math->normalize((string) ($totalSpentRaw ?? '0.00'));

        if ($budget === null) {
            return [
                'has_budget' => false,
                'period_year' => $year,
                'period_month' => $month,
                'budgeted_amount' => '0.00',
                'spent_amount' => $totalSpent,
                'remaining_amount' => '0.00',
                'utilization_percent' => '0.00',
            ];
        }

        $budgetedAmount = $this->math->normalize((string) $budget->total_amount);
        $remainingAmount = $this->math->subtract($budgetedAmount, $totalSpent);

        return [
            'has_budget' => true,
            'budget_id' => $budget->id,
            'budget_uuid' => $budget->uuid,
            'period_year' => $year,
            'period_month' => $month,
            'budgeted_amount' => $budgetedAmount,
            'spent_amount' => $totalSpent,
            'remaining_amount' => $remainingAmount,
            'utilization_percent' => $this->math->percentage($totalSpent, $budgetedAmount),
        ];
    }

    /**
     * @return array<string, mixed>
     */
    private function getSavingsProgressSummary(Family $family): array
    {
        $goals = SavingsGoal::query()
            ->where('family_id', $family->id)
            ->where('status', 'active')
            ->orderBy('target_date')
            ->orderBy('id')
            ->get();

        $totalTarget = '0.00';
        $totalCurrent = '0.00';
        $items = [];

        foreach ($goals as $goal) {
            $target = $this->math->normalize((string) $goal->target_amount);
            $current = $this->math->normalize((string) $goal->current_amount);

            $totalTarget = $this->math->add($totalTarget, $target);
            $totalCurrent = $this->math->add($totalCurrent, $current);

            $items[] = [
                'id' => $goal->id,
                'uuid' => $goal->uuid,
                'name' => $goal->name,
                'target_amount' => $target,
                'current_amount' => $current,
                'progress_percent' => $this->math->percentage($current, $target),
                'target_date' => $goal->target_date?->toDateString(),
            ];
        }

        return [
            'active_goals_count' => count($items),
            'total_target_amount' => $totalTarget,
            'total_current_amount' => $totalCurrent,
            'overall_progress_percent' => $this->math->percentage($totalCurrent, $totalTarget),
            'goals' => $items,
        ];
    }
}
