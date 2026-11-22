<?php

declare(strict_types=1);

namespace App\Http\Middleware;

use App\Exceptions\BusinessRuleException;
use App\Models\Device;
use App\Models\Family;
use App\Models\IdempotencyKey;
use App\Models\User;
use Closure;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

class VerifyIdempotencyKey
{
    private const IDEMPOTENT_METHODS = ['POST', 'PUT', 'PATCH', 'DELETE'];

    public function handle(Request $request, Closure $next): Response
    {
        if (! in_array(strtoupper($request->method()), self::IDEMPOTENT_METHODS, true)) {
            return $next($request);
        }

        /** @var User|null $user */
        $user = $request->user();
        if ($user === null) {
            return $next($request);
        }

        $rawKey = $request->header('X-Idempotency-Key')
            ?? $request->input('idempotency_key');

        if (! is_string($rawKey) || trim($rawKey) === '') {
            return $next($request);
        }

        $rawKey = trim($rawKey);
        /** @var Family|null $activeFamily */
        $activeFamily = $request->attributes->get('active_family');
        $familyId = $activeFamily?->id;

        $keyHash = hash('sha256', implode('|', [
            (string) $user->id,
            (string) ($familyId ?? '0'),
            $rawKey,
        ]));

        $endpoint = strtoupper($request->method()).' /'.ltrim($request->path(), '/');
        $requestPayload = $request->except(['idempotency_key']);
        ksort($requestPayload);
        $requestHash = hash('sha256', $endpoint.'|'.json_encode($requestPayload));

        /** @var IdempotencyKey|null $existing */
        $existing = IdempotencyKey::query()
            ->where('key_hash', $keyHash)
            ->first();

        if ($existing !== null) {
            if ($existing->expires_at !== null && $existing->expires_at->isPast()) {
                $existing->delete();
            } else {
                if ($existing->request_hash !== $requestHash) {
                    throw new BusinessRuleException(
                        message: 'X-Idempotency-Key yang sama tidak dapat digunakan ulang untuk payload atau endpoint yang berbeda.',
                        errorCode: 'IDEMPOTENCY_KEY_PAYLOAD_MISMATCH',
                        statusCode: 409
                    );
                }

                return response()->json(
                    $existing->response_body,
                    $existing->response_code,
                    ['X-Idempotent-Replay' => 'true']
                );
            }
        }

        $response = $next($request);

        if ($response instanceof JsonResponse && $response->getStatusCode() >= 200 && $response->getStatusCode() < 300) {
            $deviceId = null;
            $deviceHeader = $request->header('X-Device-ID') ?? $request->header('X-Device-UUID');
            if (is_string($deviceHeader) && $deviceHeader !== '') {
                $deviceId = Device::query()
                    ->where('user_id', $user->id)
                    ->where(function ($q) use ($deviceHeader): void {
                        $q->where('uuid', $deviceHeader)
                            ->orWhere('device_identifier', $deviceHeader);
                    })
                    ->value('id');
            }

            $decoded = json_decode((string) $response->getContent(), true);
            if (is_array($decoded)) {
                IdempotencyKey::query()->updateOrCreate(
                    ['key_hash' => $keyHash],
                    [
                        'family_id' => $familyId,
                        'user_id' => $user->id,
                        'device_id' => $deviceId,
                        'endpoint' => substr($endpoint, 0, 191),
                        'request_hash' => $requestHash,
                        'response_code' => $response->getStatusCode(),
                        'response_body' => $decoded,
                        'expires_at' => now()->addHours(48),
                        'created_at' => now(),
                    ]
                );
            }
        }

        return $response;
    }
}
