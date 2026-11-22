<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Responses\ApiResponse;
use App\Models\ActivityLog;
use App\Models\Family;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class ActivityLogController extends Controller
{
    public function index(Request $request): JsonResponse
    {
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $filter = (string) $request->query('filter', 'all');
        $perPage = min(max((int) $request->query('per_page', 30), 1), 100);

        $query = ActivityLog::query()
            ->where('family_id', $family->id)
            ->with('user:id,name,email')
            ->orderByDesc('id');

        if ($filter === 'updated') {
            $query->where('action', 'like', '%.updated');
        } elseif ($filter === 'deleted') {
            $query->where('action', 'like', '%.deleted');
        } elseif ($filter === 'created') {
            $query->where('action', 'like', '%.created');
        }

        $paginator = $query->paginate($perPage);

        $paginator->getCollection()->transform(static function (ActivityLog $log): array {
            return [
                'id' => $log->id,
                'action' => $log->action,
                'auditable_type' => $log->auditable_type,
                'auditable_id' => $log->auditable_id,
                'auditable_uuid' => $log->auditable_uuid,
                'actor_name' => $log->user?->name ?? 'Sistem',
                'actor_email' => $log->user?->email,
                'old_values' => $log->old_values_json,
                'new_values' => $log->new_values_json,
                'created_at' => $log->created_at?->toIso8601String(),
            ];
        });

        return ApiResponse::success(
            data: $paginator,
            message: 'Riwayat aktivitas, edit, dan hapus berhasil dimuat.'
        );
    }
}
