<?php

declare(strict_types=1);

namespace App\Models\Concerns;

use App\Models\Family;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

trait BelongsToFamily
{
    public function family(): BelongsTo
    {
        return $this->belongsTo(Family::class, 'family_id');
    }

    public function scopeForFamily(Builder $query, int|Family $family): Builder
    {
        $familyId = $family instanceof Family ? $family->id : $family;

        return $query->where($this->qualifyColumn('family_id'), $familyId);
    }
}
