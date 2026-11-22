<?php

declare(strict_types=1);

namespace App\Models;

use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;

class Family extends Model
{
    use HasFactory, HasUuid, SoftDeletes;

    protected $fillable = [
        'uuid',
        'name',
        'description',
        'currency_code',
        'timezone',
        'owner_user_id',
    ];

    public function owner(): BelongsTo
    {
        return $this->belongsTo(User::class, 'owner_user_id');
    }

    public function members(): HasMany
    {
        return $this->hasMany(FamilyMember::class, 'family_id');
    }

    public function users(): BelongsToMany
    {
        return $this->belongsToMany(User::class, 'family_members', 'family_id', 'user_id')
            ->withPivot(['uuid', 'family_role_id', 'role_slug', 'status', 'joined_at'])
            ->wherePivotNull('deleted_at')
            ->wherePivot('status', 'active')
            ->withTimestamps();
    }

    public function roles(): HasMany
    {
        return $this->hasMany(FamilyRole::class, 'family_id');
    }

    public function invitations(): HasMany
    {
        return $this->hasMany(FamilyInvitation::class, 'family_id');
    }

    public function wallets(): HasMany
    {
        return $this->hasMany(Wallet::class, 'family_id');
    }

    public function categories(): HasMany
    {
        return $this->hasMany(Category::class, 'family_id');
    }

    public function transactions(): HasMany
    {
        return $this->hasMany(Transaction::class, 'family_id');
    }

    public function walletEntries(): HasMany
    {
        return $this->hasMany(WalletEntry::class, 'family_id');
    }

    public function budgets(): HasMany
    {
        return $this->hasMany(Budget::class, 'family_id');
    }

    public function savingsGoals(): HasMany
    {
        return $this->hasMany(SavingsGoal::class, 'family_id');
    }

    public function debts(): HasMany
    {
        return $this->hasMany(Debt::class, 'family_id');
    }

    public function bills(): HasMany
    {
        return $this->hasMany(Bill::class, 'family_id');
    }

    public function recurringTransactions(): HasMany
    {
        return $this->hasMany(RecurringTransaction::class, 'family_id');
    }

    public function syncOperations(): HasMany
    {
        return $this->hasMany(SyncOperation::class, 'family_id');
    }

    public function syncCursors(): HasMany
    {
        return $this->hasMany(SyncCursor::class, 'family_id');
    }

    public function activityLogs(): HasMany
    {
        return $this->hasMany(ActivityLog::class, 'family_id');
    }
}
