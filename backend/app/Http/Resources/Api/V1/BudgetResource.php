<?php

declare(strict_types=1);

namespace App\Http\Resources\Api\V1;

use App\Models\Budget;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin Budget
 */
class BudgetResource extends JsonResource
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
            'period_year' => $this->period_year,
            'period_month' => $this->period_month,
            'total_amount' => (string) $this->total_amount,
            'notes' => $this->notes,
            'revision' => $this->revision,
            'created_by_user_id' => $this->created_by_user_id,
            'created_by' => $this->whenLoaded('createdBy', fn () => $this->createdBy !== null ? [
                'id' => $this->createdBy->id,
                'uuid' => $this->createdBy->uuid,
                'name' => $this->createdBy->name,
            ] : null),
            'details' => BudgetDetailResource::collection($this->whenLoaded('details')),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
