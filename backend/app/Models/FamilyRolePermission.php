<?php

declare(strict_types=1);

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class FamilyRolePermission extends Model
{
    protected $fillable = [
        'family_role_id',
        'family_permission_id',
    ];

    public function role(): BelongsTo
    {
        return $this->belongsTo(FamilyRole::class, 'family_role_id');
    }

    public function permission(): BelongsTo
    {
        return $this->belongsTo(FamilyPermission::class, 'family_permission_id');
    }
}
