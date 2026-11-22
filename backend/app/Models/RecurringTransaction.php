<?php

declare(strict_types=1);

namespace App\Models;

use App\Enums\TransactionType;
use App\Enums\TransactionVisibility;
use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\SoftDeletes;

class RecurringTransaction extends Model
{
    use BelongsToFamily, HasFactory, HasUuid, SoftDeletes;

    protected $fillable = [
        'uuid',
        'family_id',
        'wallet_id',
        'destination_wallet_id',
        'category_id',
        'created_by_user_id',
        'type',
        'visibility',
        'amount',
        'frequency',
        'next_run_date',
        'last_run_at',
        'description',
        'is_active',
        'revision',
    ];

    protected function casts(): array
    {
        return [
            'type' => TransactionType::class,
            'visibility' => TransactionVisibility::class,
            'amount' => 'decimal:2',
            'next_run_date' => 'date:Y-m-d',
            'last_run_at' => 'datetime',
            'is_active' => 'boolean',
            'revision' => 'integer',
        ];
    }

    public function wallet(): BelongsTo
    {
        return $this->belongsTo(Wallet::class, 'wallet_id');
    }

    public function destinationWallet(): BelongsTo
    {
        return $this->belongsTo(Wallet::class, 'destination_wallet_id');
    }

    public function category(): BelongsTo
    {
        return $this->belongsTo(Category::class, 'category_id');
    }

    public function createdBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by_user_id');
    }
}
