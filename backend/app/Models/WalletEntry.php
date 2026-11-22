<?php

declare(strict_types=1);

namespace App\Models;

use App\Enums\LedgerDirection;
use App\Enums\LedgerEntryType;
use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use LogicException;

class WalletEntry extends Model
{
    use BelongsToFamily, HasFactory, HasUuid;

    public const UPDATED_AT = null;

    protected $fillable = [
        'uuid',
        'family_id',
        'wallet_id',
        'transaction_id',
        'reversed_entry_id',
        'created_by_user_id',
        'entry_type',
        'direction',
        'amount',
        'balance_before',
        'balance_after',
        'occurred_at',
        'description',
        'created_at',
    ];

    protected function casts(): array
    {
        return [
            'entry_type' => LedgerEntryType::class,
            'direction' => LedgerDirection::class,
            'amount' => 'decimal:2',
            'balance_before' => 'decimal:2',
            'balance_after' => 'decimal:2',
            'occurred_at' => 'datetime',
            'created_at' => 'datetime',
        ];
    }

    protected static function booted(): void
    {
        static::updating(function (): void {
            throw new LogicException('Financial ledger entries (wallet_entries) are immutable and cannot be updated directly. Create a reversal entry instead.');
        });

        static::deleting(function (): void {
            throw new LogicException('Financial ledger entries (wallet_entries) are immutable and cannot be deleted. Create a reversal entry instead.');
        });
    }

    public function wallet(): BelongsTo
    {
        return $this->belongsTo(Wallet::class, 'wallet_id');
    }

    public function transaction(): BelongsTo
    {
        return $this->belongsTo(Transaction::class, 'transaction_id');
    }

    public function reversedEntry(): BelongsTo
    {
        return $this->belongsTo(self::class, 'reversed_entry_id');
    }

    public function createdBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'created_by_user_id');
    }
}
