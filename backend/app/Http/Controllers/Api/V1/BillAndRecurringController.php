<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Exceptions\BusinessRuleException;
use App\Http\Controllers\Controller;
use App\Http\Resources\Api\V1\TransactionResource;
use App\Http\Responses\ApiResponse;
use App\Models\Bill;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\RecurringTransaction;
use App\Models\User;
use App\Services\FinancialPlanningService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;

class BillAndRecurringController extends Controller
{
    public function __construct(
        private readonly FinancialPlanningService $planningService
    ) {}

    public function indexBills(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('viewAny', [Bill::class, $family]);

        $perPage = min(max((int) $request->query('per_page', 20), 1), 100);
        $paginator = $this->planningService->paginateBills($family, $perPage);

        return ApiResponse::success(
            data: $paginator,
            message: 'Daftar tagihan rutin keluarga berhasil dimuat.'
        );
    }

    public function storeBill(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('create', [Bill::class, $family]);

        $validated = $request->validate([
            'uuid' => ['nullable', 'uuid', 'unique:bills,uuid'],
            'category_id' => ['required'],
            'default_wallet_id' => ['nullable'],
            'name' => ['required', 'string', 'max:150'],
            'amount' => ['required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'due_day' => ['nullable', 'integer', 'min:1', 'max:31'],
            'frequency' => ['nullable', 'string', 'in:monthly,yearly,one_time'],
            'next_due_date' => ['required', 'date'],
            'remind_days_before' => ['nullable', 'integer', 'min:0', 'max:30'],
            'is_active' => ['nullable', 'boolean'],
        ]);

        $bill = $this->planningService->createBill($user, $family, $validated, $request);

        return ApiResponse::created(
            data: $bill,
            message: 'Tagihan rutin baru berhasil dibuat.'
        );
    }

    public function updateBill(Request $request, string $billId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $bill = $this->planningService->findBillInFamilyOrFail($family, $billId);
        Gate::forUser($user)->authorize('update', $bill);

        $validated = $request->validate([
            'name' => ['sometimes', 'required', 'string', 'max:150'],
            'amount' => ['sometimes', 'required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'next_due_date' => ['sometimes', 'required', 'date'],
            'frequency' => ['nullable', 'string', 'in:monthly,yearly,one_time'],
            'is_active' => ['nullable', 'boolean'],
        ]);

        $updated = $this->planningService->updateBill($user, $family, $bill, $validated, $request);

        return ApiResponse::success(
            data: $updated,
            message: 'Tagihan rutin berhasil diperbarui.'
        );
    }

    public function destroyBill(Request $request, string $billId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $bill = $this->planningService->findBillInFamilyOrFail($family, $billId);
        Gate::forUser($user)->authorize('update', $bill);

        $this->planningService->deleteBill($user, $family, $bill, $request);

        return ApiResponse::success(
            data: null,
            message: 'Tagihan rutin berhasil dihapus.'
        );
    }

    public function indexRecurring(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('viewAny', [Bill::class, $family]);

        $perPage = min(max((int) $request->query('per_page', 20), 1), 100);
        $paginator = $this->planningService->paginateRecurringTransactions($family, $perPage);

        return ApiResponse::success(
            data: $paginator,
            message: 'Daftar jadwal transaksi berulang berhasil dimuat.'
        );
    }

    public function storeRecurring(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('create', [Bill::class, $family]);

        $validated = $request->validate([
            'uuid' => ['nullable', 'uuid', 'unique:recurring_transactions,uuid'],
            'wallet_id' => ['required'],
            'destination_wallet_id' => ['nullable'],
            'category_id' => ['nullable'],
            'type' => ['required', 'string', 'in:income,expense,transfer'],
            'visibility' => ['nullable', 'string', 'in:shared,private'],
            'amount' => ['required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'frequency' => ['required', 'string', 'in:daily,weekly,monthly,yearly'],
            'next_run_date' => ['required', 'date'],
            'description' => ['nullable', 'string', 'max:255'],
            'is_active' => ['nullable', 'boolean'],
        ]);

        $recurring = $this->planningService->createRecurringTransaction($user, $family, $validated, $request);

        return ApiResponse::created(
            data: $recurring,
            message: 'Jadwal transaksi berulang berhasil dibuat.'
        );
    }

    public function updateRecurring(Request $request, string $recurringId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('create', [Bill::class, $family]);

        $recurring = $this->planningService->findRecurringInFamilyOrFail($family, $recurringId);

        $validated = $request->validate([
            'wallet_id' => ['sometimes', 'required'],
            'category_id' => ['nullable'],
            'amount' => ['sometimes', 'required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'frequency' => ['sometimes', 'required', 'string', 'in:daily,weekly,monthly,yearly'],
            'next_run_date' => ['sometimes', 'required', 'date'],
            'description' => ['nullable', 'string', 'max:255'],
            'is_active' => ['nullable', 'boolean'],
        ]);

        $updated = $this->planningService->updateRecurringTransaction($user, $family, $recurring, $validated, $request);

        return ApiResponse::success(
            data: $updated,
            message: 'Jadwal transaksi berulang berhasil diperbarui.'
        );
    }

    public function destroyRecurring(Request $request, string $recurringId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('create', [Bill::class, $family]);

        $recurring = $this->planningService->findRecurringInFamilyOrFail($family, $recurringId);

        $this->planningService->deleteRecurringTransaction($user, $family, $recurring, $request);

        return ApiResponse::success(
            data: null,
            message: 'Jadwal transaksi berulang berhasil dihapus.'
        );
    }

    public function runRecurring(Request $request, string $recurringId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        Gate::forUser($user)->authorize('create', [Bill::class, $family]);

        $query = RecurringTransaction::query()->forFamily($family);
        $recurring = is_numeric($recurringId) && ctype_digit($recurringId)
            ? $query->where('id', (int) $recurringId)->first()
            : $query->where('uuid', $recurringId)->first();

        if ($recurring === null) {
            throw new BusinessRuleException(
                message: 'Jadwal transaksi berulang tidak ditemukan.',
                errorCode: 'RECURRING_NOT_FOUND',
                statusCode: 404
            );
        }

        $transaction = $this->planningService->executeRecurringTransaction(
            actor: $user,
            family: $family,
            member: $membership,
            recurring: $recurring,
            request: $request
        );

        return ApiResponse::created(
            data: [
                'transaction' => new TransactionResource($transaction),
                'recurring' => $recurring->fresh(),
            ],
            message: 'Transaksi berulang berhasil dieksekusi ke buku besar.'
        );
    }
}
