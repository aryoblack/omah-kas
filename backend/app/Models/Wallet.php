<?php

declare(strict_types=1);

namespace App\Models;

use App\Enums\TransactionVisibility;
use App\Enums\WalletType;
use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;

class Wallet extends Model
{
    use BelongsToFamily, HasFactory, HasUuid, SoftDeletes;

    protected $fillable = [
        'uuid',
        'family_id',
        'created_by_user_id',
        'owner_user_id',
        'name',
        'type',
        'visibility',
        'currency_code',
        'account_number',
        'institution_name',
        'initial_balance',
        'cached_balance',
        'color',
        'icon',
        'is_excluded_from_total',
        'is_archived',
        'revision',
    ];

    protected function casts(): array
    {
        return [
            'type' => WalletType::class,
            'visibility' => TransactionVisibility::class,
            'initial_balance' => 'decimal:2',
            'cached_balance' => 'decimal:2',
            'is_excluded_from_total' => 'boolean',
            'is_archived' => 'boolean',
            'revision' => 'integer',
        ];
    }

    public function createdBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by_user_id');
    }

    public function owner(): BelongsTo
    {
        return $this->belongsTo(User::class, 'owner_user_id');
    }

    public function transactions(): HasMany
    {
        return $this->hasMany(Transaction::class, 'wallet_id');
    }

    public function incomingTransfers(): HasMany
    {
        return $this->hasMany(Transaction::class, 'destination_wallet_id');
    }

    public function entries(): HasMany
    {
        return $this->hasMany(WalletEntry::class, 'wallet_id');
    }

    public function scopeVisibleToMember(Builder $query, FamilyMember $member): Builder
    {
        if ($member->hasPermission('transaction.view_private')) {
            return $query;
        }

        return $query->where(function (Builder $q) use ($member): void {
            $q->where($this->qualifyColumn('visibility'), TransactionVisibility::SHARED->value)
                ->orWhere(function (Builder $privateQuery) use ($member): void {
                    $privateQuery
                        ->where($this->qualifyColumn('visibility'), TransactionVisibility::PRIVATE->value)
                        ->where($this->qualifyColumn('owner_user_id'), $member->user_id);
                });
        });
    }
}
