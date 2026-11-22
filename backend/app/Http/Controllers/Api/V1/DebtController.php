<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Responses\ApiResponse;
use App\Models\Debt;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\User;
use App\Services\FinancialMathService;
use App\Services\FinancialPlanningService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;

class DebtController extends Controller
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

        Gate::forUser($user)->authorize('viewAny', [Debt::class, $family]);

        $type = $request->query('type') ? (string) $request->query('type') : null;
        $perPage = min(max((int) $request->query('per_page', 20), 1), 100);
        $paginator = $this->planningService->paginateDebts($family, $type, $perPage);

        $paginator->getCollection()->transform(fn (Debt $d) => $this->formatDebt($d));

        return ApiResponse::success(
            data: $paginator,
            message: 'Daftar utang dan piutang berhasil dimuat.'
        );
    }

    public function store(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('create', [Debt::class, $family]);

        $validated = $request->validate([
            'uuid' => ['nullable', 'uuid', 'unique:debts,uuid'],
            'type' => ['required', 'string', 'in:payable,receivable'],
            'counterparty_name' => ['required', 'string', 'max:150'],
            'counterparty_contact' => ['nullable', 'string', 'max:100'],
            'principal_amount' => ['required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'start_date' => ['nullable', 'date'],
            'due_date' => ['nullable', 'date'],
            'notes' => ['nullable', 'string', 'max:2000'],
        ]);

        $debt = $this->planningService->createDebt($user, $family, $validated, $request);

        return ApiResponse::created(
            data: $this->formatDebt($debt),
            message: 'Catatan utang/piutang berhasil dibuat.'
        );
    }

    public function update(Request $request, string $debtId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $debt = $this->planningService->findDebtInFamilyOrFail($family, $debtId);
        Gate::forUser($user)->authorize('update', $debt);

        $validated = $request->validate([
            'counterparty_name' => ['sometimes', 'required', 'string', 'max:150'],
            'counterparty_contact' => ['nullable', 'string', 'max:100'],
            'principal_amount' => ['sometimes', 'required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'due_date' => ['nullable', 'date'],
            'notes' => ['nullable', 'string', 'max:2000'],
            'status' => ['nullable', 'string', 'in:open,partial,settled'],
        ]);

        $updated = $this->planningService->updateDebt($user, $family, $debt, $validated, $request);

        return ApiResponse::success(
            data: $this->formatDebt($updated),
            message: 'Catatan utang/piutang berhasil diperbarui.'
        );
    }

    public function destroy(Request $request, string $debtId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $debt = $this->planningService->findDebtInFamilyOrFail($family, $debtId);
        Gate::forUser($user)->authorize('update', $debt);

        $this->planningService->deleteDebt($user, $family, $debt, $request);

        return ApiResponse::success(
            data: null,
            message: 'Catatan utang/piutang berhasil dihapus.'
        );
    }

    public function recordPayment(Request $request, string $debtId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $debt = $this->planningService->findDebtInFamilyOrFail($family, $debtId);

        Gate::forUser($user)->authorize('update', $debt);

        $validated = $request->validate([
            'uuid' => ['nullable', 'uuid', 'unique:debt_payments,uuid'],
            'wallet_id' => ['nullable'],
            'amount' => ['required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'payment_date' => ['nullable', 'date'],
            'allow_overpayment' => ['nullable', 'boolean'],
            'notes' => ['nullable', 'string', 'max:255'],
        ]);

        $payment = $this->planningService->recordDebtPayment(
            actor: $user,
            family: $family,
            member: $membership,
            debt: $debt,
            data: $validated,
            request: $request
        );

        return ApiResponse::created(
            data: [
                'id' => $payment->id,
                'uuid' => $payment->uuid,
                'debt_id' => $payment->debt_id,
                'wallet_id' => $payment->wallet_id,
                'transaction_id' => $payment->transaction_id,
                'amount' => (string) $payment->amount,
                'payment_date' => $payment->payment_date?->toIso8601String(),
                'notes' => $payment->notes,
                'debt' => $this->formatDebt($payment->debt->fresh('payments')),
            ],
            message: 'Pembayaran cicilan utang/piutang berhasil dicatat.'
        );
    }

    /**
     * @return array<string, mixed>
     */
    private function formatDebt(Debt $debt): array
    {
        $principal = $this->math->normalize((string) $debt->principal_amount);
        $remaining = $this->math->normalize((string) $debt->remaining_amount);
        $paid = $this->math->subtract($principal, $remaining);

        return [
            'id' => $debt->id,
            'uuid' => $debt->uuid,
            'family_id' => $debt->family_id,
            'type' => $debt->type->value,
            'counterparty_name' => $debt->counterparty_name,
            'counterparty_contact' => $debt->counterparty_contact,
            'principal_amount' => $principal,
            'remaining_amount' => $remaining,
            'paid_amount' => $paid,
            'progress_percent' => $this->math->percentage($paid, $principal),
            'start_date' => $debt->start_date?->toDateString(),
            'due_date' => $debt->due_date?->toDateString(),
            'status' => $debt->status,
            'notes' => $debt->notes,
            'revision' => $debt->revision,
        ];
    }
}
