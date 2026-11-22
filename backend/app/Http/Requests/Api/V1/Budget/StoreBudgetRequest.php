<?php

declare(strict_types=1);

namespace App\Http\Requests\Api\V1\Budget;

use Illuminate\Foundation\Http\FormRequest;

class StoreBudgetRequest extends FormRequest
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
            'uuid' => ['nullable', 'uuid', 'unique:budgets,uuid'],
            'name' => ['nullable', 'string', 'max:150'],
            'period_year' => ['required', 'integer', 'min:2000', 'max:2100'],
            'period_month' => ['required', 'integer', 'min:1', 'max:12'],
            'total_amount' => ['nullable', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'notes' => ['nullable', 'string', 'max:2000'],
            'details' => ['nullable', 'array'],
            'details.*.category_id' => ['required_without:details.*.category_uuid'],
            'details.*.category_uuid' => ['required_without:details.*.category_id', 'nullable', 'uuid'],
            'details.*.amount' => ['required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'details.*.alert_threshold_percent' => ['nullable', 'integer', 'min:1', 'max:100'],
        ];
    }
}
