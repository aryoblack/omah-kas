<?php

declare(strict_types=1);

namespace App\Models;

use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;

class Budget extends Model
{
    use BelongsToFamily, HasFactory, HasUuid, SoftDeletes;

    protected $fillable = [
        'uuid',
        'family_id',
        'created_by_user_id',
        'name',
        'period_year',
        'period_month',
        'total_amount',
        'notes',
        'revision',
    ];

    protected function casts(): array
    {
        return [
            'period_year' => 'integer',
            'period_month' => 'integer',
            'total_amount' => 'decimal:2',
            'revision' => 'integer',
        ];
    }

    public function createdBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by_user_id');
    }

    public function details(): HasMany
    {
        return $this->hasMany(BudgetDetail::class, 'budget_id');
    }
}
