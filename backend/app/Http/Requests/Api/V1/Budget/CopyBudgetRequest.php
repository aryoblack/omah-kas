<?php

declare(strict_types=1);

namespace App\Http\Requests\Api\V1\Budget;

use Illuminate\Foundation\Http\FormRequest;

class CopyBudgetRequest extends FormRequest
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
            'target_year' => ['required', 'integer', 'min:2000', 'max:2100'],
            'target_month' => ['required', 'integer', 'min:1', 'max:12'],
            'source_year' => ['nullable', 'integer', 'min:2000', 'max:2100'],
            'source_month' => ['nullable', 'integer', 'min:1', 'max:12'],
            'name' => ['nullable', 'string', 'max:150'],
            'notes' => ['nullable', 'string', 'max:2000'],
        ];
    }
}
