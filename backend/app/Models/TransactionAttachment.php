<?php

declare(strict_types=1);

namespace App\Models;

use App\Models\Concerns\BelongsToFamily;
use App\Models\Concerns\HasUuid;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\SoftDeletes;

class TransactionAttachment extends Model
{
    use BelongsToFamily, HasFactory, HasUuid, SoftDeletes;

    protected $fillable = [
        'uuid',
        'family_id',
        'transaction_id',
        'uploaded_by_user_id',
        'disk',
        'file_path',
        'original_name',
        'mime_type',
        'file_size',
        'checksum_sha256',
        'revision',
    ];

    protected function casts(): array
    {
        return [
            'file_size' => 'integer',
            'revision' => 'integer',
        ];
    }

    public function transaction(): BelongsTo
    {
        return $this->belongsTo(Transaction::class, 'transaction_id');
    }

    public function uploadedBy(): BelongsTo
    {
        return $this->belongsTo(User::class, 'uploaded_by_user_id');
    }
}
