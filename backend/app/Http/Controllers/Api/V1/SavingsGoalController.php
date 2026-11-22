<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Responses\ApiResponse;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\SavingsGoal;
use App\Models\User;
use App\Services\FinancialMathService;
use App\Services\FinancialPlanningService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;

class SavingsGoalController extends Controller
{
    public function __construct(
        private readonly FinancialPlanningService $planningService,
        private readonly FinancialMathService $math
    ) {}

    public function index(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('viewAny', [SavingsGoal::class, $family]);

        $perPage = min(max((int) $request->query('per_page', 20), 1), 100);
        $paginator = $this->planningService->paginateSavingsGoals($family, $perPage);

        $paginator->getCollection()->transform(fn (SavingsGoal $g) => $this->formatGoal($g));

        return ApiResponse::success(
            data: $paginator,
            message: 'Daftar target tabungan berhasil dimuat.'
        );
    }

    public function store(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('create', [SavingsGoal::class, $family]);

        $validated = $request->validate([
            'uuid' => ['nullable', 'uuid', 'unique:savings_goals,uuid'],
            'linked_wallet_id' => ['nullable'],
            'name' => ['required', 'string', 'max:150'],
            'target_amount' => ['required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'target_date' => ['nullable', 'date'],
            'color' => ['nullable', 'string', 'max:16'],
            'icon' => ['nullable', 'string', 'max:64'],
        ]);

        $goal = $this->planningService->createSavingsGoal($user, $family, $validated, $request);

        return ApiResponse::created(
            data: $this->formatGoal($goal),
            message: 'Target tabungan baru berhasil dibuat.'
        );
    }

    public function update(Request $request, string $goalId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $goal = $this->planningService->findSavingsGoalInFamilyOrFail($family, $goalId);
        Gate::forUser($user)->authorize('update', $goal);

        $validated = $request->validate([
            'name' => ['sometimes', 'required', 'string', 'max:150'],
            'target_amount' => ['sometimes', 'required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'target_date' => ['nullable', 'date'],
            'color' => ['nullable', 'string', 'max:16'],
            'icon' => ['nullable', 'string', 'max:64'],
            'status' => ['nullable', 'string', 'in:active,completed,cancelled'],
        ]);

        $updated = $this->planningService->updateSavingsGoal($user, $family, $goal, $validated, $request);

        return ApiResponse::success(
            data: $this->formatGoal($updated),
            message: 'Target tabungan berhasil diperbarui.'
        );
    }

    public function destroy(Request $request, string $goalId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $goal = $this->planningService->findSavingsGoalInFamilyOrFail($family, $goalId);
        Gate::forUser($user)->authorize('update', $goal);

        $this->planningService->deleteSavingsGoal($user, $family, $goal, $request);

        return ApiResponse::success(
            data: null,
            message: 'Target tabungan berhasil dihapus.'
        );
    }

    public function recordEntry(Request $request, string $goalId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $goal = $this->planningService->findSavingsGoalInFamilyOrFail($family, $goalId);

        Gate::forUser($user)->authorize('update', $goal);

        $validated = $request->validate([
            'uuid' => ['nullable', 'uuid', 'unique:savings_entries,uuid'],
            'wallet_id' => ['nullable'],
            'direction' => ['nullable', 'string', 'in:credit,debit'],
            'amount' => ['required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'entry_date' => ['nullable', 'date'],
            'notes' => ['nullable', 'string', 'max:255'],
        ]);

        $entry = $this->planningService->recordSavingsEntry(
            actor: $user,
            family: $family,
            member: $membership,
            goal: $goal,
            data: $validated,
            request: $request
        );

        return ApiResponse::created(
            data: [
                'id' => $entry->id,
                'uuid' => $entry->uuid,
                'savings_goal_id' => $entry->savings_goal_id,
                'wallet_id' => $entry->wallet_id,
                'transaction_id' => $entry->transaction_id,
                'direction' => $entry->direction->value,
                'amount' => (string) $entry->amount,
                'entry_date' => $entry->entry_date?->toIso8601String(),
                'notes' => $entry->notes,
                'goal' => $this->formatGoal($entry->savingsGoal->fresh(['linkedWallet', 'entries'])),
            ],
            message: 'Mutasi tabungan berhasil dicatat.'
        );
    }

    /**
     * @return array<string, mixed>
     */
    private function formatGoal(SavingsGoal $goal): array
    {
        $target = $this->math->normalize((string) $goal->target_amount);
        $current = $this->math->normalize((string) $goal->current_amount);

        return [
            'id' => $goal->id,
            'uuid' => $goal->uuid,
            'family_id' => $goal->family_id,
            'linked_wallet_id' => $goal->linked_wallet_id,
            'name' => $goal->name,
            'target_amount' => $target,
            'current_amount' => $current,
            'remaining_amount' => max(0, (float) $this->math->subtract($target, $current)) > 0
                ? $this->math->subtract($target, $current)
                : '0.00',
            'progress_percent' => $this->math->percentage($current, $target),
            'target_date' => $goal->target_date?->toDateString(),
            'color' => $goal->color,
            'icon' => $goal->icon,
            'status' => $goal->status,
            'revision' => $goal->revision,
        ];
    }
}
