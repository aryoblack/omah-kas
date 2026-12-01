<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Responses\ApiResponse;
use Illuminate\Http\JsonResponse;

class AppVersionController extends Controller
{
    /**
     * Return current mobile release metadata for client auto-update checks.
     */
    public function __invoke(): JsonResponse
    {
        $android = config('app_version.android');

        return ApiResponse::success([
            'android' => [
                'latest_version' => (string) ($android['latest_version'] ?? '1.0.0'),
                'latest_build_number' => (int) ($android['latest_build_number'] ?? 1),
                'min_supported_build_number' => (int) ($android['min_supported_build_number'] ?? 1),
                'apk_url' => (string) ($android['apk_url'] ?? ''),
                'offline_apk_url' => (string) ($android['offline_apk_url'] ?? ''),
                'release_notes' => (string) ($android['release_notes'] ?? ''),
            ],
        ], 'Informasi versi aplikasi berhasil dimuat.');
    }
}
