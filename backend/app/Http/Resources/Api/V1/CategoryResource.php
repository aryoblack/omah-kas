<?php

declare(strict_types=1);

namespace App\Http\Resources\Api\V1;

use App\Models\Category;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin Category
 */
class CategoryResource extends JsonResource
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
            'parent_id' => $this->parent_id,
            'name' => $this->name,
            'type' => $this->type->value,
            'icon' => $this->icon,
            'color' => $this->color,
            'is_system' => $this->is_system,
            'sort_order' => $this->sort_order,
            'revision' => $this->revision,
            'parent' => $this->whenLoaded('parent', fn () => $this->parent !== null ? [
                'id' => $this->parent->id,
                'uuid' => $this->parent->uuid,
                'name' => $this->parent->name,
            ] : null),
            'created_at' => $this->created_at?->toIso8601String(),
            'updated_at' => $this->updated_at?->toIso8601String(),
        ];
    }
}
