<?php

declare(strict_types=1);

namespace App\Models;

use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\SoftDeletes;

class Bill extends Model
{
    use BelongsToFamily, HasFactory, HasUuid, SoftDeletes;

    protected $fillable = [
        'uuid',
        'family_id',
        'category_id',
        'default_wallet_id',
        'created_by_user_id',
        'name',
        'amount',
        'due_day',
        'frequency',
        'next_due_date',
        'remind_days_before',
        'is_active',
        'revision',
    ];

    protected function casts(): array
    {
        return [
            'amount' => 'decimal:2',
            'due_day' => 'integer',
            'next_due_date' => 'date:Y-m-d',
            'remind_days_before' => 'integer',
            'is_active' => 'boolean',
            'revision' => 'integer',
        ];
    }

    public function category(): BelongsTo
    {
        return $this->belongsTo(Category::class, 'category_id');
    }

    public function defaultWallet(): BelongsTo
    {
        return $this->belongsTo(Wallet::class, 'default_wallet_id');
    }

    public function createdBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by_user_id');
    }
}
