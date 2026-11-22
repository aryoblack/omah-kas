<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Sync\RegisterSyncDeviceRequest;
use App\Http\Requests\Api\V1\Sync\SyncAcknowledgeRequest;
use App\Http\Requests\Api\V1\Sync\SyncPushRequest;
use App\Http\Responses\ApiResponse;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\User;
use App\Services\SyncService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class SyncController extends Controller
{
    public function __construct(
        private readonly SyncService $syncService
    ) {}

    public function registerDevice(RegisterSyncDeviceRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $result = $this->syncService->registerDevice(
            user: $user,
            family: $family,
            data: $request->validated(),
            request: $request
        );

        return ApiResponse::success(
            data: $result,
            message: 'Perangkat sinkronisasi berhasil didaftarkan.'
        );
    }

    public function push(SyncPushRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $result = $this->syncService->pushOperations(
            user: $user,
            family: $family,
            member: $membership,
            operations: $request->validated('operations'),
            deviceIdentifier: $request->validated('device_identifier'),
            request: $request
        );

        return ApiResponse::success(
            data: $result,
            message: 'Batch sinkronisasi push selesai diproses.'
        );
    }

    public function pull(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $afterCursor = max((int) $request->query('after_cursor', 0), 0);
        $limit = min(max((int) $request->query('limit', 100), 1), 500);
        $deviceIdentifier = $request->query('device_identifier')
            ? (string) $request->query('device_identifier')
            : null;

        $result = $this->syncService->pullOperations(
            user: $user,
            family: $family,
            member: $membership,
            afterCursor: $afterCursor,
            limit: $limit,
            deviceIdentifier: $deviceIdentifier,
            request: $request
        );

        return ApiResponse::success(
            data: $result,
            message: 'Data sinkronisasi pull berhasil dimuat.'
        );
    }

    public function acknowledge(SyncAcknowledgeRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $result = $this->syncService->acknowledgeCursor(
            user: $user,
            family: $family,
            acknowledgedCursor: (int) $request->validated('last_acknowledged_cursor'),
            deviceIdentifier: $request->validated('device_identifier'),
            request: $request
        );

        return ApiResponse::success(
            data: $result,
            message: 'Cursor sinkronisasi perangkat berhasil diperbarui.'
        );
    }

    public function status(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $deviceIdentifier = $request->query('device_identifier')
            ? (string) $request->query('device_identifier')
            : null;

        $result = $this->syncService->getStatus(
            user: $user,
            family: $family,
            member: $membership,
            deviceIdentifier: $deviceIdentifier,
            request: $request
        );

        return ApiResponse::success(
            data: $result,
            message: 'Status sinkronisasi perangkat berhasil dimuat.'
        );
    }

    public function bootstrap(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');
        /** @var FamilyMember $membership */
        $membership = $request->attributes->get('active_membership');

        $deviceIdentifier = $request->query('device_identifier')
            ? (string) $request->query('device_identifier')
            : null;

        $result = $this->syncService->getBootstrapSnapshot(
            user: $user,
            family: $family,
            member: $membership,
            deviceIdentifier: $deviceIdentifier,
            request: $request
        );

        return ApiResponse::success(
            data: $result,
            message: 'Snapshot bootstrap sinkronisasi keluarga berhasil dimuat.'
        );
    }
}
