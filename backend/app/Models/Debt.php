<?php

declare(strict_types=1);

namespace App\Models;

use App\Enums\DebtType;
use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;

class Debt extends Model
{
    use BelongsToFamily, HasFactory, HasUuid, SoftDeletes;

    protected $fillable = [
        'uuid',
        'family_id',
        'created_by_user_id',
        'type',
        'counterparty_name',
        'counterparty_contact',
        'principal_amount',
        'remaining_amount',
        'start_date',
        'due_date',
        'status',
        'notes',
        'revision',
    ];

    protected function casts(): array
    {
        return [
            'type' => DebtType::class,
            'principal_amount' => 'decimal:2',
            'remaining_amount' => 'decimal:2',
            'start_date' => 'date',
            'due_date' => 'date',
            'revision' => 'integer',
        ];
    }

    public function createdBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by_user_id');
    }

    public function payments(): HasMany
    {
        return $this->hasMany(DebtPayment::class, 'debt_id');
    }
}
