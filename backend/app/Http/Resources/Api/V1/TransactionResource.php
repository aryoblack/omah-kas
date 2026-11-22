<?php

declare(strict_types=1);

namespace App\Http\Resources\Api\V1;

use App\Models\Transaction;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin Transaction
 */
class TransactionResource extends JsonResource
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
            'type' => $this->type->value,
            'visibility' => $this->visibility->value,
            'amount' => (string) $this->amount,
            'transaction_date' => $this->transaction_date?->toIso8601String(),
            'description' => $this->description,
            'notes' => $this->notes,
            'reference_number' => $this->reference_number,
            'wallet_id' => $this->wallet_id,
            'destination_wallet_id' => $this->destination_wallet_id,
            'category_id' => $this->category_id,
            'created_by_user_id' => $this->created_by_user_id,
            'owner_user_id' => $this->owner_user_id,
            'revision' => $this->revision,
            'is_deleted' => $this->trashed(),
            'deleted_at' => $this->deleted_at?->toIso8601String(),
            'wallet' => $this->whenLoaded('wallet', fn () => $this->wallet !== null ? [
                'id' => $this->wallet->id,
                'uuid' => $this->wallet->uuid,
                'name' => $this->wallet->name,
                'type' => $this->wallet->type->value,
                'cached_balance' => (string) $this->wallet->cached_balance,
            ] : null),
            'destination_wallet' => $this->whenLoaded('destinationWallet', fn () => $this->destinationWallet !== null ? [
                'id' => $this->destinationWallet->id,
                'uuid' => $this->destinationWallet->uuid,
                'name' => $this->destinationWallet->name,
                'type' => $this->destinationWallet->type->value,
                'cached_balance' => (string) $this->destinationWallet->cached_balance,
            ] : null),
            'category' => $this->whenLoaded('category', fn () => $this->category !== null ? [
                'id' => $this->category->id,
                'uuid' => $this->category->uuid,
                'name' => $this->category->name,
                'type' => $this->category->type->value,
                'icon' => $this->category->icon,
                'color' => $this->category->color,
            ] : null),
            'created_by' => $this->whenLoaded('createdBy', fn () => $this->createdBy !== null ? [
                'id' => $this->createdBy->id,
                'uuid' => $this->createdBy->uuid,
                'name' => $this->createdBy->name,
            ] : null),
            'owner' => $this->whenLoaded('owner', fn () => $this->owner !== null ? [
                'id' => $this->owner->id,
                'uuid' => $this->owner->uuid,
                'name' => $this->owner->name,
            ] : null),
            'wallet_entries' => WalletEntryResource::collection($this->whenLoaded('walletEntries')),
            'attachments' => TransactionAttachmentResource::collection($this->whenLoaded('attachments')),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
