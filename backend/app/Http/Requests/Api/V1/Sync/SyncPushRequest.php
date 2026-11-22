<?php

declare(strict_types=1);

namespace App\Http\Requests\Api\V1\Sync;

use Illuminate\Foundation\Http\FormRequest;

class SyncPushRequest extends FormRequest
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
            'operations' => ['required', 'array', 'min:1', 'max:100'],
            'operations.*.operation_uuid' => ['required', 'uuid'],
            'operations.*.entity_type' => ['required', 'string', 'in:transaction,wallet,category,budget'],
            'operations.*.entity_uuid' => ['required', 'uuid'],
            'operations.*.action' => ['required', 'string', 'in:upsert,delete'],
            'operations.*.base_revision' => ['nullable', 'integer', 'min:0'],
            'operations.*.force_overwrite' => ['nullable', 'boolean'],
            'operations.*.payload' => ['nullable', 'array'],
        ];
    }
}
