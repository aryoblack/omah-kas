<?php

declare(strict_types=1);

namespace App\Http\Resources\Api\V1;

use App\Models\TransactionAttachment;
use Illuminate\Http\Request;
use Illuminate\Http\Resources\Json\JsonResource;

/**
 * @mixin TransactionAttachment
 */
class TransactionAttachmentResource extends JsonResource
{
    /**
     * @return array<string, mixed>
     */
    public function toArray(Request $request): array
    {
        return [
            'id' => $this->id,
            'uuid' => $this->uuid,
            'family_id' => $this->family_id,
            'transaction_id' => $this->transaction_id,
            'original_name' => $this->original_name,
            'mime_type' => $this->mime_type,
            'file_size' => $this->file_size,
            'checksum_sha256' => $this->checksum_sha256,
            'download_url' => url("/api/v1/attachments/{$this->uuid}/download"),
            'created_at' => $this->created_at?->toIso8601String(),
        ];
    }
}
