<?php

declare(strict_types=1);

namespace App\Http\Requests\Api\V1\Wallet;

use Illuminate\Foundation\Http\FormRequest;

class StoreWalletRequest extends FormRequest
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
            'uuid' => ['nullable', 'uuid', 'unique:wallets,uuid'],
            'name' => ['required', 'string', 'max:150'],
            'type' => ['required', 'string', 'in:cash,bank,e-wallet,savings,other'],
            'visibility' => ['nullable', 'string', 'in:shared,private'],
            'owner_user_id' => ['nullable', 'integer', 'exists:users,id'],
            'currency_code' => ['nullable', 'string', 'size:3', 'regex:/^[A-Za-z]{3}$/'],
            'account_number' => ['nullable', 'string', 'max:64'],
            'institution_name' => ['nullable', 'string', 'max:128'],
            'initial_balance' => ['nullable', 'numeric', 'min:0', 'regex:/^\d+(\.\d{1,2})?$/'],
            'color' => ['nullable', 'string', 'max:16'],
            'icon' => ['nullable', 'string', 'max:64'],
            'is_excluded_from_total' => ['nullable', 'boolean'],
            'is_archived' => ['nullable', 'boolean'],
        ];
    }
}
