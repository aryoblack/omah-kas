<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Wallet\StoreWalletRequest;
use App\Http\Requests\Api\V1\Wallet\UpdateWalletRequest;
use App\Http\Resources\Api\V1\WalletEntryResource;
use App\Http\Resources\Api\V1\WalletResource;
use App\Http\Responses\ApiResponse;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\User;
use App\Models\Wallet;
use App\Services\LedgerService;
use App\Services\WalletService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;

class WalletController extends Controller
{
    public function __construct(
        private readonly WalletService $walletService,
        private readonly LedgerService $ledgerService
    ) {}

    public function index(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        Gate::forUser($user)->authorize('viewAny', [Wallet::class, $family]);

        $perPage = min(max((int) $request->query('per_page', 20), 1), 100);
        $paginator = $this->walletService->paginateForFamily(
            family: $family,
            member: $membership,
            filters: $request->only(['type', 'visibility', 'is_archived', 'search']),
            perPage: $perPage
        );

        return ApiResponse::success(
            data: WalletResource::collection($paginator),
            message: 'Daftar rekening dan dompet berhasil dimuat.'
        );
    }

    public function store(StoreWalletRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('create', [Wallet::class, $family]);

        $wallet = $this->walletService->createWallet($user, $family, $request->validated(), $request);

        return ApiResponse::created(
            data: new WalletResource($wallet),
            message: 'Rekening atau dompet baru berhasil dibuat.'
        );
    }

    public function show(Request $request, string $walletId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $wallet = $this->walletService->findInFamilyOrFail($family, $walletId);

        Gate::forUser($user)->authorize('view', $wallet);

        return ApiResponse::success(
            data: new WalletResource($wallet),
            message: 'Detail rekening berhasil dimuat.'
        );
    }

    public function update(UpdateWalletRequest $request, string $walletId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $wallet = $this->walletService->findInFamilyOrFail($family, $walletId);

        Gate::forUser($user)->authorize('update', $wallet);

        $updated = $this->walletService->updateWallet($user, $wallet, $request->validated(), $request);

        return ApiResponse::success(
            data: new WalletResource($updated),
            message: 'Rekening berhasil diperbarui.'
        );
    }

    public function destroy(Request $request, string $walletId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $wallet = $this->walletService->findInFamilyOrFail($family, $walletId);

        Gate::forUser($user)->authorize('delete', $wallet);

        $this->walletService->deleteWallet($user, $wallet, $request);

        return ApiResponse::success(
            message: 'Rekening berhasil dihapus.'
        );
    }

    public function balance(Request $request, string $walletId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $wallet = $this->walletService->findInFamilyOrFail($family, $walletId);

        Gate::forUser($user)->authorize('view', $wallet);

        $summary = $this->ledgerService->calculateBalanceSummary($wallet);

        return ApiResponse::success(
            data: array_merge([
                'wallet_id' => $wallet->id,
                'wallet_uuid' => $wallet->uuid,
                'name' => $wallet->name,
                'currency_code' => $wallet->currency_code,
            ], $summary),
            message: 'Saldo dan rekonsiliasi buku besar rekening berhasil dimuat.'
        );
    }

    public function entries(Request $request, string $walletId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $wallet = $this->walletService->findInFamilyOrFail($family, $walletId);

        Gate::forUser($user)->authorize('view', $wallet);

        $perPage = min(max((int) $request->query('per_page', 20), 1), 100);
        $paginator = $this->walletService->paginateEntries($wallet, $perPage);

        return ApiResponse::success(
            data: WalletEntryResource::collection($paginator),
            message: 'Riwayat mutasi buku besar rekening berhasil dimuat.'
        );
    }

    public function reconcile(Request $request, string $walletId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $wallet = $this->walletService->findInFamilyOrFail($family, $walletId);

        Gate::forUser($user)->authorize('update', $wallet);

        $summary = $this->ledgerService->reconcileWallet($wallet);

        return ApiResponse::success(
            data: array_merge([
                'wallet_id' => $wallet->id,
                'wallet_uuid' => $wallet->uuid,
                'name' => $wallet->name,
                'currency_code' => $wallet->currency_code,
            ], $summary),
            message: 'Rekonsiliasi saldo rekening dengan buku besar berhasil dijalankan.'
        );
    }
}
