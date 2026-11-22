<?php

declare(strict_types=1);

namespace App\Http\Resources\Api\V1;

use App\Models\BudgetDetail;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin BudgetDetail
 */
class BudgetDetailResource extends JsonResource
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
            'budget_id' => $this->budget_id,
            'category_id' => $this->category_id,
            'amount' => (string) $this->amount,
            'alert_threshold_percent' => $this->alert_threshold_percent,
            'revision' => $this->revision,
            'category' => $this->whenLoaded('category', fn () => $this->category !== null ? [
                'id' => $this->category->id,
                'uuid' => $this->category->uuid,
                'name' => $this->category->name,
                'type' => $this->category->type->value,
                'icon' => $this->category->icon,
                'color' => $this->category->color,
            ] : null),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
