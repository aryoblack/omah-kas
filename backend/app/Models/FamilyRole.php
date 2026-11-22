<?php

declare(strict_types=1);

namespace App\Models;

use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;

class FamilyRole extends Model
{
    use HasFactory, HasUuid;

    protected $fillable = [
        'uuid',
        'family_id',
        'slug',
        'name',
        'description',
        'is_system',
    ];

    protected function casts(): array
    {
        return [
            'is_system' => 'boolean',
        ];
    }

    public function family(): BelongsTo
    {
        return $this->belongsTo(Family::class, 'family_id');
    }

    public function permissions(): BelongsToMany
    {
        return $this->belongsToMany(
            FamilyPermission::class,
            'family_role_permissions',
            'family_role_id',
            'family_permission_id'
        )->withTimestamps();
    }

    public function rolePermissions(): HasMany
    {
        return $this->hasMany(FamilyRolePermission::class, 'family_role_id');
    }

    public function members(): HasMany
    {
        return $this->hasMany(FamilyMember::class, 'family_role_id');
    }
}
