<?php

declare(strict_types=1);

namespace App\Models;

use App\Enums\SyncAction;
use App\Enums\TransactionVisibility;
use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class SyncOperation extends Model
{
    use BelongsToFamily, HasFactory, HasUuid;

    public const UPDATED_AT = null;

    protected string $uuidColumn = 'operation_uuid';

    protected $fillable = [
        'operation_uuid',
        'family_id',
        'user_id',
        'device_id',
        'entity_type',
        'entity_uuid',
        'visibility',
        'owner_user_id',
        'action',
        'entity_revision',
        'payload',
        'created_at',
    ];

    protected function casts(): array
    {
        return [
            'visibility' => TransactionVisibility::class,
            'action' => SyncAction::class,
            'entity_revision' => 'integer',
            'payload' => 'array',
            'created_at' => 'datetime',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class, 'user_id');
    }

    public function owner(): BelongsTo
    {
        return $this->belongsTo(User::class, 'owner_user_id');
    }

    public function device(): BelongsTo
    {
        return $this->belongsTo(Device::class, 'device_id');
    }
}
