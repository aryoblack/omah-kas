<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Exceptions\BusinessRuleException;
use App\Http\Controllers\Controller;
use App\Http\Responses\ApiResponse;
use App\Models\AppNotification;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class NotificationController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $perPage = min(max((int) $request->query('per_page', 20), 1), 100);
        $query = AppNotification::query()
            ->where('user_id', $user->id)
            ->orderByDesc('created_at')
            ->orderByDesc('id');

        if ($request->boolean('unread_only')) {
            $query->whereNull('read_at');
        }

        return ApiResponse::success(
            data: $query->paginate($perPage),
            message: 'Daftar notifikasi berhasil dimuat.'
        );
    }

    public function markAsRead(Request $request, string $notificationId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $query = AppNotification::query()->where('user_id', $user->id);
        $notification = is_numeric($notificationId) && ctype_digit($notificationId)
            ? $query->where('id', (int) $notificationId)->first()
            : $query->where('uuid', $notificationId)->first();

        if ($notification === null) {
            throw new BusinessRuleException(
                message: 'Notifikasi tidak ditemukan.',
                errorCode: 'NOTIFICATION_NOT_FOUND',
                statusCode: 404
            );
        }

        $notification->update(['read_at' => now()]);

        return ApiResponse::success(
            data: $notification->fresh(),
            message: 'Notifikasi telah ditandai dibaca.'
        );
    }

    public function markAllAsRead(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        AppNotification::query()
            ->where('user_id', $user->id)
            ->whereNull('read_at')
            ->update(['read_at' => now()]);

        return ApiResponse::success(
            message: 'Seluruh notifikasi telah ditandai dibaca.'
        );
    }
}
