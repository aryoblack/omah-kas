<?php

declare(strict_types=1);

namespace App\Http\Requests\Api\V1\Transaction;

use Illuminate\Foundation\Http\FormRequest;

class StoreTransferRequest extends FormRequest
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
            'visibility' => ['nullable', 'string', 'in:shared,private'],
            'wallet_id' => ['required_without_all:wallet_uuid,source_wallet_id'],
            'wallet_uuid' => ['required_without_all:wallet_id,source_wallet_id', 'nullable', 'uuid'],
            'source_wallet_id' => ['required_without_all:wallet_id,wallet_uuid'],
            'destination_wallet_id' => ['required_without:destination_wallet_uuid'],
            'destination_wallet_uuid' => ['required_without:destination_wallet_id', 'nullable', 'uuid'],
            'amount' => ['required', 'numeric', 'gt:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'transaction_date' => ['nullable', 'date'],
            'description' => ['nullable', 'string', 'max:255'],
            'notes' => ['nullable', 'string', 'max:2000'],
            'reference_number' => ['nullable', 'string', 'max:100'],
        ];
    }
}
