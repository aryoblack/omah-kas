<?php

declare(strict_types=1);

namespace App\Models;

use App\Enums\TransactionType;
use App\Enums\TransactionVisibility;
use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;

class Transaction extends Model
{
    use BelongsToFamily, HasFactory, HasUuid, SoftDeletes;

    protected $fillable = [
        'uuid',
        'family_id',
        'wallet_id',
        'destination_wallet_id',
        'category_id',
        'created_by_user_id',
        'owner_user_id',
        'type',
        'visibility',
        'amount',
        'transaction_date',
        'description',
        'notes',
        'reference_number',
        'revision',
    ];

    protected function casts(): array
    {
        return [
            'type' => TransactionType::class,
            'visibility' => TransactionVisibility::class,
            'amount' => 'decimal:2',
            'transaction_date' => 'datetime',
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

    public function owner(): BelongsTo
    {
        return $this->belongsTo(User::class, 'owner_user_id');
    }

    public function walletEntries(): HasMany
    {
        return $this->hasMany(WalletEntry::class, 'transaction_id');
    }

    public function attachments(): HasMany
    {
        return $this->hasMany(TransactionAttachment::class, 'transaction_id');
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
