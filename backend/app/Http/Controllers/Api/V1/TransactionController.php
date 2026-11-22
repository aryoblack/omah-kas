<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Enums\TransactionType;
use App\Exceptions\BusinessRuleException;
use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Transaction\StoreTransactionRequest;
use App\Http\Requests\Api\V1\Transaction\StoreTransferRequest;
use App\Http\Requests\Api\V1\Transaction\UpdateTransactionRequest;
use App\Http\Requests\Api\V1\Transaction\UploadTransactionAttachmentRequest;
use App\Http\Resources\Api\V1\TransactionAttachmentResource;
use App\Http\Resources\Api\V1\TransactionResource;
use App\Http\Responses\ApiResponse;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\Transaction;
use App\Models\TransactionAttachment;
use App\Models\User;
use App\Services\FamilyService;
use App\Services\TransactionService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;
use Illuminate\Support\Facades\Storage;
use Symfony\Component\HttpFoundation\StreamedResponse;

class TransactionController extends Controller
{
    public function __construct(
        private readonly TransactionService $transactionService,
        private readonly FamilyService $familyService
    ) {}

    public function index(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        Gate::forUser($user)->authorize('viewAny', [Transaction::class, $family]);

        $perPage = min(max((int) $request->query('per_page', 20), 1), 100);
        $paginator = $this->transactionService->paginateForFamily(
            family: $family,
            member: $membership,
            filters: $request->only([
                'type',
                'visibility',
                'wallet_id',
                'category_id',
                'date_from',
                'date_to',
                'search',
                'include_trashed',
            ]),
            perPage: $perPage
        );

        return ApiResponse::success(
            data: TransactionResource::collection($paginator),
            message: 'Daftar transaksi berhasil dimuat.'
        );
    }

    public function store(StoreTransactionRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        Gate::forUser($user)->authorize('create', [Transaction::class, $family]);

        $transaction = $this->transactionService->createTransaction(
            actor: $user,
            family: $family,
            actorMembership: $membership,
            data: $request->validated(),
            request: $request
        );

        return ApiResponse::created(
            data: new TransactionResource($transaction),
            message: 'Transaksi berhasil dicatat.'
        );
    }

    public function transfer(StoreTransferRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        Gate::forUser($user)->authorize('create', [Transaction::class, $family]);

        $payload = array_merge($request->validated(), [
            'type' => TransactionType::TRANSFER->value,
        ]);

        $transaction = $this->transactionService->createTransaction(
            actor: $user,
            family: $family,
            actorMembership: $membership,
            data: $payload,
            request: $request
        );

        return ApiResponse::created(
            data: new TransactionResource($transaction),
            message: 'Transfer antar-rekening berhasil dicatat.'
        );
    }

    public function show(Request $request, string $uuid): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family|null $activeFamily */
        $activeFamily = $request->attributes->get('active_family');

        $transaction = $this->transactionService->findByIdentifierOrFail($uuid, $activeFamily, true);

        Gate::forUser($user)->authorize('view', $transaction);

        return ApiResponse::success(
            data: new TransactionResource($transaction),
            message: 'Detail transaksi berhasil dimuat.'
        );
    }

    public function update(UpdateTransactionRequest $request, string $uuid): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family|null $activeFamily */
        $activeFamily = $request->attributes->get('active_family');

        $transaction = $this->transactionService->findByIdentifierOrFail($uuid, $activeFamily);

        Gate::forUser($user)->authorize('update', $transaction);

        $family = $transaction->family;
        $membership = $this->familyService->getActiveMembershipOrFail($user, $family);

        $updated = $this->transactionService->updateTransaction(
            actor: $user,
            family: $family,
            actorMembership: $membership,
            transaction: $transaction,
            data: $request->validated(),
            request: $request
        );

        return ApiResponse::success(
            data: new TransactionResource($updated),
            message: 'Transaksi berhasil dikoreksi dan buku besar diperbarui.'
        );
    }

    public function destroy(Request $request, string $uuid): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family|null $activeFamily */
        $activeFamily = $request->attributes->get('active_family');

        $transaction = $this->transactionService->findByIdentifierOrFail($uuid, $activeFamily, true);

        Gate::forUser($user)->authorize('delete', $transaction);

        $this->transactionService->deleteTransaction(
            actor: $user,
            family: $transaction->family,
            transaction: $transaction,
            request: $request
        );

        return ApiResponse::success(
            message: 'Transaksi berhasil dihapus dan entri pembalik (reversal) telah dicatat pada buku besar.'
        );
    }

    public function restore(Request $request, string $uuid): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family|null $activeFamily */
        $activeFamily = $request->attributes->get('active_family');

        $transaction = $this->transactionService->findByIdentifierOrFail($uuid, $activeFamily, true);

        Gate::forUser($user)->authorize('restore', $transaction);

        $restored = $this->transactionService->restoreTransaction(
            actor: $user,
            family: $transaction->family,
            transaction: $transaction,
            request: $request
        );

        return ApiResponse::success(
            data: new TransactionResource($restored),
            message: 'Transaksi berhasil dipulihkan dan entri buku besar telah dicatat kembali.'
        );
    }

    public function uploadAttachment(UploadTransactionAttachmentRequest $request, string $uuid): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family|null $activeFamily */
        $activeFamily = $request->attributes->get('active_family');

        $transaction = $this->transactionService->findByIdentifierOrFail($uuid, $activeFamily);

        Gate::forUser($user)->authorize('update', $transaction);

        $attachment = $this->transactionService->uploadAttachment(
            actor: $user,
            transaction: $transaction,
            file: $request->file('file'),
            request: $request
        );

        return ApiResponse::created(
            data: new TransactionAttachmentResource($attachment),
            message: 'Lampiran bukti transaksi berhasil diunggah.'
        );
    }

    public function downloadAttachment(Request $request, string $uuid): StreamedResponse
    {
        /** @var User $user */
        $user = $request->user();

        $attachment = TransactionAttachment::query()
            ->where('uuid', $uuid)
            ->with('transaction')
            ->first();

        if ($attachment === null || $attachment->transaction === null) {
            throw new BusinessRuleException(
                message: 'Lampiran bukti transaksi tidak ditemukan.',
                errorCode: 'ATTACHMENT_NOT_FOUND',
                statusCode: 404
            );
        }

        Gate::forUser($user)->authorize('view', $attachment->transaction);

        if (! Storage::disk($attachment->disk)->exists($attachment->file_path)) {
            throw new BusinessRuleException(
                message: 'File lampiran tidak ditemukan di penyimpanan.',
                errorCode: 'ATTACHMENT_FILE_MISSING',
                statusCode: 404
            );
        }

        return Storage::disk($attachment->disk)->download(
            $attachment->file_path,
            $attachment->original_name
        );
    }
}
