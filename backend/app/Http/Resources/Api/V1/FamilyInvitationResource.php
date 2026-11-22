<?php

declare(strict_types=1);

namespace App\Http\Resources\Api\V1;

use App\Models\FamilyInvitation;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin FamilyInvitation
 */
class FamilyInvitationResource extends JsonResource
{
    public function __construct($resource, private readonly ?string $plainCode = null)
    {
        parent::__construct($resource);
    }

    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'uuid' => $this->uuid,
            'family_id' => $this->family_id,
            'email' => $this->email,
            'code_prefix' => $this->code_prefix,
            'invitation_code' => $this->when($this->plainCode !== null, $this->plainCode),
            'status' => $this->status,
            'expires_at' => $this->expires_at?->toIso8601String(),
            'accepted_at' => $this->accepted_at?->toIso8601String(),
            'role' => new FamilyRoleResource($this->whenLoaded('role')),
            'invited_by' => $this->whenLoaded('invitedBy', fn () => [
                'id' => $this->invitedBy->id,
                'uuid' => $this->invitedBy->uuid,
                'name' => $this->invitedBy->name,
            ]),
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
