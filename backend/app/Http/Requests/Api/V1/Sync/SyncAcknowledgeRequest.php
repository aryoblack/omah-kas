<?php

declare(strict_types=1);

namespace App\Http\Requests\Api\V1\Sync;

use Illuminate\Foundation\Http\FormRequest;

class SyncAcknowledgeRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    /**
     * @return array<string, mixed>
     */
    public function rules(): array
    {
        return [
            'device_identifier' => ['nullable', 'string', 'max:128'],
            'last_acknowledged_cursor' => ['required', 'integer', 'min:0'],
        ];
    }
}
