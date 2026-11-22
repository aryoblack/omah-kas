<?php

declare(strict_types=1);

namespace App\Http\Requests\Api\V1\Family;

use Illuminate\Foundation\Http\FormRequest;

class UpdateFamilyMemberRequest extends FormRequest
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
            'role' => ['sometimes', 'required', 'string', 'in:owner,admin,member,viewer'],
            'custom_permissions' => ['nullable', 'array'],
            'custom_permissions.*' => ['boolean'],
        ];
    }
}
