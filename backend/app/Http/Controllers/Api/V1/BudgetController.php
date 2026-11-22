<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Budget\CopyBudgetRequest;
use App\Http\Requests\Api\V1\Budget\StoreBudgetRequest;
use App\Http\Requests\Api\V1\Budget\UpdateBudgetRequest;
use App\Http\Resources\Api\V1\BudgetResource;
use App\Http\Responses\ApiResponse;
use App\Models\Budget;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\User;
use App\Services\BudgetService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;

class BudgetController extends Controller
{
    public function __construct(
        private readonly BudgetService $budgetService
    ) {}

    public function index(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('viewAny', [Budget::class, $family]);

        $perPage = min(max((int) $request->query('per_page', 15), 1), 100);
        $paginator = $this->budgetService->paginateForFamily(
            family: $family,
            filters: $request->only(['period_year', 'period_month']),
            perPage: $perPage
        );

        return ApiResponse::success(
            data: BudgetResource::collection($paginator),
            message: 'Daftar anggaran bulanan berhasil dimuat.'
        );
    }

    public function store(StoreBudgetRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('create', [Budget::class, $family]);

        $budget = $this->budgetService->createBudget(
            actor: $user,
            family: $family,
            data: $request->validated(),
            request: $request
        );

        return ApiResponse::created(
            data: new BudgetResource($budget),
            message: 'Anggaran bulanan berhasil dibuat.'
        );
    }

    public function show(Request $request, string $budgetId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $budget = $this->budgetService->findInFamilyOrFail($family, $budgetId);

        Gate::forUser($user)->authorize('view', $budget);

        return ApiResponse::success(
            data: new BudgetResource($budget),
            message: 'Detail anggaran bulanan berhasil dimuat.'
        );
    }

    public function update(UpdateBudgetRequest $request, string $budgetId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $budget = $this->budgetService->findInFamilyOrFail($family, $budgetId);

        Gate::forUser($user)->authorize('update', $budget);

        $updated = $this->budgetService->updateBudget(
            actor: $user,
            family: $family,
            budget: $budget,
            data: $request->validated(),
            request: $request
        );

        return ApiResponse::success(
            data: new BudgetResource($updated),
            message: 'Anggaran bulanan berhasil diperbarui.'
        );
    }

    public function destroy(Request $request, string $budgetId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $budget = $this->budgetService->findInFamilyOrFail($family, $budgetId);

        Gate::forUser($user)->authorize('delete', $budget);

        $this->budgetService->deleteBudget($user, $family, $budget, $request);

        return ApiResponse::success(
            message: 'Anggaran bulanan berhasil dihapus.'
        );
    }

    public function progress(Request $request, string $budgetId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $budget = $this->budgetService->findInFamilyOrFail($family, $budgetId);

        Gate::forUser($user)->authorize('view', $budget);

        $progress = $this->budgetService->calculateBudgetProgress(
            family: $family,
            member: $membership,
            budget: $budget
        );

        return ApiResponse::success(
            data: $progress,
            message: 'Progres dan realisasi anggaran berhasil dimuat.'
        );
    }

    public function copyPrevious(CopyBudgetRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('create', [Budget::class, $family]);

        $copied = $this->budgetService->copyFromPreviousPeriod(
            actor: $user,
            family: $family,
            data: $request->validated(),
            request: $request
        );

        return ApiResponse::created(
            data: new BudgetResource($copied),
            message: 'Anggaran berhasil disalin dari periode sebelumnya.'
        );
    }
}
