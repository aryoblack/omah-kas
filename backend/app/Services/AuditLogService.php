<?php

declare(strict_types=1);

namespace App\Services;

use App\Models\ActivityLog;
use App\Models\Device;
use App\Models\Family;
use App\Models\User;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Http\Request;

class AuditLogService
{
    private const SENSITIVE_KEYS = [
        'password',
        'password_confirmation',
        'current_password',
        'token',
        'access_token',
        'refresh_token',
        'invitation_code',
        'invitation_code_hash',
        'remember_token',
    ];

    /**
     * @param  array<string, mixed>|null  $oldValues
     * @param  array<string, mixed>|null  $newValues
     */
    public function record(
        string $action,
        Model|string $auditable,
        ?User $user = null,
        ?Family $family = null,
        ?array $oldValues = null,
        ?array $newValues = null,
        ?Request $request = null,
        ?Device $device = null
    ): ActivityLog {
        $req = $request ?? (app()->bound('request') ? request() : null);
        $actor = $user ?? $req?->user();

        $auditableType = $auditable instanceof Model ? $auditable->getMorphClass() : $auditable;
        $auditableId = $auditable instanceof Model ? (int) $auditable->getKey() : null;
        $auditableUuid = $auditable instanceof Model && isset($auditable->uuid) ? (string) $auditable->uuid : null;

        $resolvedFamilyId = $family?->id;
        if ($resolvedFamilyId === null && $auditable instanceof Model) {
            if ($auditable instanceof Family) {
                $resolvedFamilyId = (int) $auditable->getKey();
            } elseif (isset($auditable->family_id)) {
                $resolvedFamilyId = (int) $auditable->family_id;
            }
        }

        $resolvedDeviceId = $device?->id;
        if ($resolvedDeviceId === null && $req !== null && $actor !== null) {
            $deviceHeader = $req->header('X-Device-ID') ?? $req->header('X-Device-UUID');
            if (is_string($deviceHeader) && $deviceHeader !== '') {
                $resolvedDeviceId = Device::query()
                    ->where('user_id', $actor->id)
                    ->where(function ($q) use ($deviceHeader): void {
                        $q->where('uuid', $deviceHeader)
                            ->orWhere('device_identifier', $deviceHeader);
                    })
                    ->value('id');
            }
        }

        return ActivityLog::query()->create([
            'family_id' => $resolvedFamilyId,
            'user_id' => $actor?->id,
            'device_id' => $resolvedDeviceId,
            'action' => $action,
            'auditable_type' => $auditableType,
            'auditable_id' => $auditableId,
            'auditable_uuid' => $auditableUuid,
            'old_values_json' => $this->sanitize($oldValues),
            'new_values_json' => $this->sanitize($newValues),
            'ip_address' => $req?->ip(),
            'user_agent' => $req !== null ? substr((string) $req->userAgent(), 0, 255) : null,
            'created_at' => now(),
        ]);
    }

    /**
     * @param  array<string, mixed>|null  $values
     * @return array<string, mixed>|null
     */
    private function sanitize(?array $values): ?array
    {
        if ($values === null) {
            return null;
        }

        $sanitized = [];
        foreach ($values as $key => $value) {
            if (in_array(strtolower((string) $key), self::SENSITIVE_KEYS, true)) {
                continue;
            }

            $sanitized[$key] = is_array($value) ? $this->sanitize($value) : $value;
        }

        return $sanitized;
    }
}
