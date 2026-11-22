<?php

declare(strict_types=1);

namespace App\Http\Resources\Api\V1;

use App\Models\WalletEntry;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin WalletEntry
 */
class WalletEntryResource extends JsonResource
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
            'wallet_id' => $this->wallet_id,
            'transaction_id' => $this->transaction_id,
            'reversed_entry_id' => $this->reversed_entry_id,
            'entry_type' => $this->entry_type->value,
            'direction' => $this->direction->value,
            'amount' => (string) $this->amount,
            'balance_before' => (string) $this->balance_before,
            'balance_after' => (string) $this->balance_after,
            'occurred_at' => $this->occurred_at?->toIso8601String(),
            'description' => $this->description,
            'created_by' => $this->whenLoaded('createdBy', fn () => $this->createdBy !== null ? [
                'id' => $this->createdBy->id,
                'uuid' => $this->createdBy->uuid,
                'name' => $this->createdBy->name,
            ] : null),
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
