<?php

declare(strict_types=1);

namespace App\Http\Resources\Api\V1;

use App\Models\Wallet;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin Wallet
 */
class WalletResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'uuid' => $this->uuid,
            'family_id' => $this->family_id,
            'name' => $this->name,
            'type' => $this->type->value,
            'type_label' => $this->type->label(),
            'visibility' => $this->visibility->value,
            'currency_code' => $this->currency_code,
            'account_number' => $this->account_number,
            'institution_name' => $this->institution_name,
            'initial_balance' => (string) $this->initial_balance,
            'cached_balance' => (string) $this->cached_balance,
            'balance' => (string) $this->cached_balance,
            'color' => $this->color,
            'icon' => $this->icon,
            'is_excluded_from_total' => $this->is_excluded_from_total,
            'is_archived' => $this->is_archived,
            'revision' => $this->revision,
            'owner_user_id' => $this->owner_user_id,
            'created_by_user_id' => $this->created_by_user_id,
            'owner' => $this->whenLoaded('owner', fn () => $this->owner !== null ? [
                'id' => $this->owner->id,
                'uuid' => $this->owner->uuid,
                'name' => $this->owner->name,
            ] : null),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
