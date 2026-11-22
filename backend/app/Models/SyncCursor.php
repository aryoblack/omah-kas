<?php

declare(strict_types=1);

namespace App\Models;

use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class SyncCursor extends Model
{
    use BelongsToFamily, HasFactory, HasUuid;

    protected $fillable = [
        'uuid',
        'family_id',
        'user_id',
        'device_id',
        'last_acknowledged_cursor',
        'last_pushed_at',
        'last_pulled_at',
    ];

    protected function casts(): array
    {
        return [
            'last_acknowledged_cursor' => 'integer',
            'last_pushed_at' => 'datetime',
            'last_pulled_at' => 'datetime',
        ];
    }

    public function user(): BelongsTo
    {
        return $this->belongsTo(User::class, 'user_id');
    }

    public function device(): BelongsTo
    {
        return $this->belongsTo(Device::class, 'device_id');
    }
}
