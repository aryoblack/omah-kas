<?php

declare(strict_types=1);

namespace App\Http\Requests\Api\V1\Transaction;

use Illuminate\Foundation\Http\FormRequest;

class StoreTransactionRequest extends FormRequest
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
            'uuid' => ['nullable', 'uuid', 'unique:transactions,uuid'],
            'type' => ['required', 'string', 'in:income,expense,transfer'],
            'visibility' => ['nullable', 'string', 'in:shared,private'],
            'owner_user_id' => ['nullable', 'integer', 'exists:users,id'],
            'wallet_id' => ['required_without:wallet_uuid'],
            'wallet_uuid' => ['required_without:wallet_id', 'nullable', 'uuid'],
            'destination_wallet_id' => ['nullable'],
            'destination_wallet_uuid' => ['nullable', 'uuid'],
            'category_id' => ['nullable'],
            'category_uuid' => ['nullable', 'uuid'],
            'amount' => ['required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'transaction_date' => ['nullable', 'date'],
            'description' => ['nullable', 'string', 'max:255'],
            'notes' => ['nullable', 'string', 'max:2000'],
            'reference_number' => ['nullable', 'string', 'max:100'],
        ];
    }
}
