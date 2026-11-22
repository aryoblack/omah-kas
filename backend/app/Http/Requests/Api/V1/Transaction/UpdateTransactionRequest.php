<?php

declare(strict_types=1);

namespace App\Http\Requests\Api\V1\Transaction;

use Illuminate\Foundation\Http\FormRequest;

class UpdateTransactionRequest extends FormRequest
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
            'type' => ['sometimes', 'required', 'string', 'in:income,expense,transfer'],
            'visibility' => ['sometimes', 'required', 'string', 'in:shared,private'],
            'wallet_id' => ['sometimes'],
            'wallet_uuid' => ['sometimes', 'nullable', 'uuid'],
            'destination_wallet_id' => ['sometimes', 'nullable'],
            'destination_wallet_uuid' => ['sometimes', 'nullable', 'uuid'],
            'category_id' => ['sometimes', 'nullable'],
            'category_uuid' => ['sometimes', 'nullable', 'uuid'],
            'amount' => ['sometimes', 'required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'transaction_date' => ['sometimes', 'required', 'date'],
            'description' => ['nullable', 'string', 'max:255'],
            'notes' => ['nullable', 'string', 'max:2000'],
            'reference_number' => ['nullable', 'string', 'max:100'],
        ];
    }
}
