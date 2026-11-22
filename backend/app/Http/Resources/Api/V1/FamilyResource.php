<?php

declare(strict_types=1);

namespace App\Http\Resources\Api\V1;

use App\Models\Family;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin Family
 */
class FamilyResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        $user = $request->user();
        $myMembership = null;

        if ($user !== null && $this->relationLoaded('members')) {
            $myMembership = $this->members->firstWhere('user_id', $user->id);
        }

        return [
            'id' => $this->id,
            'uuid' => $this->uuid,
            'name' => $this->name,
            'description' => $this->description,
            'currency_code' => $this->currency_code,
            'timezone' => $this->timezone,
            'owner_user_id' => $this->owner_user_id,
            'is_default' => $user !== null && $user->default_family_id === $this->id,
            'active_members_count' => $this->whenCounted('active_members_count'),
            'my_membership' => $myMembership !== null ? new FamilyMemberResource($myMembership) : null,
            'owner' => $this->whenLoaded('owner', fn () => [
                'id' => $this->owner->id,
                'uuid' => $this->owner->uuid,
                'name' => $this->owner->name,
                'email' => $this->owner->email,
            ]),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
