<?php

declare(strict_types=1);

namespace App\Models;

use App\Enums\FamilyRoleSlug;
use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\SoftDeletes;

class FamilyMember extends Model
{
    use BelongsToFamily, HasFactory, HasUuid, SoftDeletes;

    protected $fillable = [
        'uuid',
        'family_id',
        'user_id',
        'family_role_id',
        'role_slug',
        'custom_permissions_json',
        'status',
        'joined_at',
        'removed_at',
    ];

    protected function casts(): array
    {
        return [
            'custom_permissions_json' => 'array',
            'joined_at' => 'datetime',
            'removed_at' => 'datetime',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class, 'user_id');
    }

    public function role(): BelongsTo
    {
        return $this->belongsTo(FamilyRole::class, 'family_role_id');
    }

    public function hasPermission(string $permissionSlug): bool
    {
        if ($this->status !== 'active') {
            return false;
        }

        if ($this->role_slug === FamilyRoleSlug::OWNER->value) {
            return true;
        }

        $customPermissions = $this->custom_permissions_json ?? [];
        if (array_key_exists($permissionSlug, $customPermissions)) {
            return (bool) $customPermissions[$permissionSlug];
        }

        if ($this->relationLoaded('role') && $this->role !== null) {
            return $this->role->permissions->contains('slug', $permissionSlug);
        }

        return $this->role()
            ->whereHas('permissions', fn ($q) => $q->where('slug', $permissionSlug))
            ->exists();
    }
}
