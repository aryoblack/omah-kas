<?php

declare(strict_types=1);

namespace App\Http\Responses;

use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Resources\Json\JsonResource;
use Illuminate\Http\Resources\Json\ResourceCollection;

final class ApiResponse
{
    /**
     * @param  array<string, mixed>  $meta
     */
    public static function success(
        mixed $data = null,
        string $message = 'Operasi berhasil diproses.',
        int $status = 200,
        array $meta = []
    ): JsonResponse {
        $resolvedData = $data;
        $paginationMeta = [];

        if ($data instanceof LengthAwarePaginator) {
            $resolvedData = $data->items();
            $paginationMeta = [
                'current_page' => $data->currentPage(),
                'per_page' => $data->perPage(),
                'total' => $data->total(),
                'last_page' => $data->lastPage(),
            ];
        } elseif ($data instanceof ResourceCollection && $data->resource instanceof LengthAwarePaginator) {
            $paginator = $data->resource;
            $resolvedData = $data->resolve();
            $paginationMeta = [
                'current_page' => $paginator->currentPage(),
                'per_page' => $paginator->perPage(),
                'total' => $paginator->total(),
                'last_page' => $paginator->lastPage(),
            ];
        } elseif ($data instanceof JsonResource) {
            $resolvedData = $data->resolve();
        }

        return response()->json([
            'success' => true,
            'message' => $message,
            'data' => $resolvedData,
            'meta' => array_merge($paginationMeta, $meta, [
                'timestamp' => now()->toIso8601String(),
            ]),
        ], $status);
    }

    /**
     * @param  array<string, mixed>  $meta
     */
    public static function created(
        mixed $data = null,
        string $message = 'Data berhasil dibuat.',
        array $meta = []
    ): JsonResponse {
        return self::success($data, $message, 201, $meta);
    }

    /**
     * @param  array<string, mixed>|null  $errors
     * @param  array<string, mixed>  $meta
     */
    public static function error(
        string $message = 'Terjadi kesalahan saat memproses permintaan.',
        string $errorCode = 'BAD_REQUEST',
        int $status = 400,
        ?array $errors = null,
        array $meta = []
    ): JsonResponse {
        $payload = [
            'success' => false,
            'message' => $message,
            'error_code' => $errorCode,
            'errors' => $errors,
            'meta' => array_merge($meta, [
                'timestamp' => now()->toIso8601String(),
            ]),
        ];

        return response()->json($payload, $status);
    }
}
