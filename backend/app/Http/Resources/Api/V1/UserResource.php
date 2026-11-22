<?php

declare(strict_types=1);

namespace App\Http\Resources\Api\V1;

use App\Models\User;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin User
 */
class UserResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'uuid' => $this->uuid,
            'name' => $this->name,
            'email' => $this->email,
            'phone' => $this->phone,
            'avatar_path' => $this->avatar_path,
            'default_family_id' => $this->default_family_id,
            'locale' => $this->locale,
            'timezone' => $this->timezone,
            'email_verified_at' => $this->email_verified_at?->toIso8601String(),
            'default_family' => $this->whenLoaded('defaultFamily', fn () => $this->defaultFamily !== null ? [
                'id' => $this->defaultFamily->id,
                'uuid' => $this->defaultFamily->uuid,
                'name' => $this->defaultFamily->name,
                'currency_code' => $this->defaultFamily->currency_code,
                'timezone' => $this->defaultFamily->timezone,
            ] : null),
            'memberships' => FamilyMemberResource::collection(
                $this->whenLoaded('familyMemberships', fn () => $this->familyMemberships->where('status', 'active')->values())
            ),
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
