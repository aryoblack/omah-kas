<?php

declare(strict_types=1);

namespace App\Models;

use App\Models\Concerns\HasUuid;
use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\SoftDeletes;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;

class User extends Authenticatable
{
    /** @use HasFactory<UserFactory> */
    use HasApiTokens, HasFactory, HasUuid, Notifiable, SoftDeletes;

    protected $fillable = [
        'uuid',
        'name',
        'email',
        'phone',
        'avatar_path',
        'default_family_id',
        'locale',
        'timezone',
        'password',
        'email_verified_at',
    ];

    protected $hidden = [
        'password',
        'remember_token',
    ];

    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'default_family_id' => 'integer',
        ];
    }

    public function defaultFamily(): BelongsTo
    {
        return $this->belongsTo(Family::class, 'default_family_id');
    }

    public function ownedFamilies(): HasMany
    {
        return $this->hasMany(Family::class, 'owner_user_id');
    }

    public function familyMemberships(): HasMany
    {
        return $this->hasMany(FamilyMember::class, 'user_id');
    }

    public function families(): BelongsToMany
    {
        return $this->belongsToMany(Family::class, 'family_members', 'user_id', 'family_id')
            ->withPivot(['uuid', 'family_role_id', 'role_slug', 'status', 'joined_at'])
            ->wherePivotNull('deleted_at')
            ->wherePivot('status', 'active')
            ->withTimestamps();
    }

    public function devices(): HasMany
    {
        return $this->hasMany(Device::class, 'user_id');
    }

    public function createdTransactions(): HasMany
    {
        return $this->hasMany(Transaction::class, 'created_by_user_id');
    }

    public function ownedTransactions(): HasMany
    {
        return $this->hasMany(Transaction::class, 'owner_user_id');
    }

    public function appNotifications(): HasMany
    {
        return $this->hasMany(AppNotification::class, 'user_id');
    }

    public function activityLogs(): HasMany
    {
        return $this->hasMany(ActivityLog::class, 'user_id');
    }
}
