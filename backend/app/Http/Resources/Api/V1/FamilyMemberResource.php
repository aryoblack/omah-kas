<?php

declare(strict_types=1);

namespace App\Http\Resources\Api\V1;

use App\Models\FamilyMember;
use App\Models\FamilyPermission;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin FamilyMember
 */
class FamilyMemberResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        $effectivePermissions = $this->resolveEffectivePermissions();

        return [
            'id' => $this->id,
            'uuid' => $this->uuid,
            'family_id' => $this->family_id,
            'user_id' => $this->user_id,
            'role_slug' => $this->role_slug,
            'status' => $this->status,
            'joined_at' => $this->joined_at?->toIso8601String(),
            'custom_permissions' => $this->custom_permissions_json ?? [],
            'effective_permissions' => $effectivePermissions,
            'user' => $this->whenLoaded('user', fn () => [
                'id' => $this->user->id,
                'uuid' => $this->user->uuid,
                'name' => $this->user->name,
                'email' => $this->user->email,
                'phone' => $this->user->phone,
            ]),
            'family' => $this->whenLoaded('family', fn () => [
                'id' => $this->family->id,
                'uuid' => $this->family->uuid,
                'name' => $this->family->name,
                'currency_code' => $this->family->currency_code,
                'timezone' => $this->family->timezone,
            ]),
            'role' => new FamilyRoleResource($this->whenLoaded('role')),
        ];
    }

    /**
     * @return array<int, string>
     */
    private function resolveEffectivePermissions(): array
    {
        if ($this->role_slug === 'owner') {
            return FamilyPermission::query()->pluck('slug')->values()->all();
        }

        $rolePermissions = [];
        if ($this->relationLoaded('role') && $this->role !== null && $this->role->relationLoaded('permissions')) {
            $rolePermissions = $this->role->permissions->pluck('slug')->all();
        }

        $permissionSet = array_fill_keys($rolePermissions, true);

        foreach (($this->custom_permissions_json ?? []) as $slug => $allowed) {
            if ($allowed) {
                $permissionSet[(string) $slug] = true;
            } else {
                unset($permissionSet[(string) $slug]);
            }
        }

        return array_values(array_keys($permissionSet));
    }
}
