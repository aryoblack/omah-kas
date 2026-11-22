<?php

declare(strict_types=1);

namespace App\Models;

use App\Enums\LedgerDirection;
use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\SoftDeletes;

class SavingsEntry extends Model
{
    use BelongsToFamily, HasFactory, HasUuid, SoftDeletes;

    protected $fillable = [
        'uuid',
        'family_id',
        'savings_goal_id',
        'wallet_id',
        'transaction_id',
        'created_by_user_id',
        'direction',
        'amount',
        'entry_date',
        'notes',
        'revision',
    ];

    protected function casts(): array
    {
        return [
            'direction' => LedgerDirection::class,
            'amount' => 'decimal:2',
            'entry_date' => 'datetime',
            'revision' => 'integer',
        ];
    }

    public function savingsGoal(): BelongsTo
    {
        return $this->belongsTo(SavingsGoal::class, 'savings_goal_id');
    }

    public function wallet(): BelongsTo
    {
        return $this->belongsTo(Wallet::class, 'wallet_id');
    }

    public function transaction(): BelongsTo
    {
        return $this->belongsTo(Transaction::class, 'transaction_id');
    }

    public function createdBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by_user_id');
    }
}
