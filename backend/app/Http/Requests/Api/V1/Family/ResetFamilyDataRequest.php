<?php

declare(strict_types=1);

namespace App\Http\Requests\Api\V1\Family;

use Illuminate\Foundation\Http\FormRequest;

class ResetFamilyDataRequest extends FormRequest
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
            'mode' => ['required', 'string', 'in:transactions_only,full'],
            'password' => ['required', 'string'],
            'confirmation' => ['required', 'string', 'in:RESET'],
        ];
    }
}
