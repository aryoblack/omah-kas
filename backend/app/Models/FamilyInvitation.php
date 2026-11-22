<?php

declare(strict_types=1);

namespace App\Models;

use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class FamilyInvitation extends Model
{
    use BelongsToFamily, HasFactory, HasUuid;

    protected $fillable = [
        'uuid',
        'family_id',
        'invited_by_user_id',
        'family_role_id',
        'email',
        'invitation_code_hash',
        'code_prefix',
        'status',
        'expires_at',
        'accepted_by_user_id',
        'accepted_at',
    ];

    protected $hidden = [
        'invitation_code_hash',
    ];

    protected function casts(): array
    {
        return [
            'expires_at' => 'datetime',
            'accepted_at' => 'datetime',
        ];
    }

    public function invitedBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'invited_by_user_id');
    }

    public function acceptedBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'accepted_by_user_id');
    }

    public function role(): BelongsTo
    {
        return $this->belongsTo(FamilyRole::class, 'family_role_id');
    }
}
