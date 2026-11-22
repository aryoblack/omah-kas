<?php

declare(strict_types=1);

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;

class FamilyPermission extends Model
{
    use HasFactory;

    protected $fillable = [
        'slug',
        'name',
        'module',
        'description',
    ];

    public function roles(): BelongsToMany
    {
        return $this->belongsToMany(
            FamilyRole::class,
            'family_role_permissions',
            'family_permission_id',
            'family_role_id'
        )->withTimestamps();
    }
}
