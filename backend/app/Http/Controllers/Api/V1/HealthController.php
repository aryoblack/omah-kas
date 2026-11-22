<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Responses\ApiResponse;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\DB;

class HealthController extends Controller
{
    public function __invoke(): JsonResponse
    {
        $dbConnected = false;

        try {
            DB::connection()->getPdo();
            $dbConnected = true;
        } catch (\Throwable) {
            $dbConnected = false;
        }

        return ApiResponse::success(
            data: [
                'service' => config('app.name'),
                'api_version' => 'v1',
                'status' => $dbConnected ? 'healthy' : 'degraded',
                'database_connected' => $dbConnected,
                'locale' => config('app.locale'),
                'timezone' => config('app.timezone'),
                'default_currency' => config('app.currency', 'IDR'),
            ],
            message: 'Layanan Family Finance API v1 aktif.'
        );
    }
}
