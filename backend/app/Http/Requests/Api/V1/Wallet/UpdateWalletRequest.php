<?php

declare(strict_types=1);

namespace App\Http\Requests\Api\V1\Wallet;

use Illuminate\Foundation\Http\FormRequest;

class UpdateWalletRequest extends FormRequest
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
            'name' => ['sometimes', 'required', 'string', 'max:150'],
            'type' => ['sometimes', 'required', 'string', 'in:cash,bank,e-wallet,savings,other'],
            'visibility' => ['sometimes', 'required', 'string', 'in:shared,private'],
            'account_number' => ['nullable', 'string', 'max:64'],
            'institution_name' => ['nullable', 'string', 'max:128'],
            'color' => ['nullable', 'string', 'max:16'],
            'icon' => ['nullable', 'string', 'max:64'],
            'is_excluded_from_total' => ['sometimes', 'boolean'],
            'is_archived' => ['sometimes', 'boolean'],
            // Explicitly passed through to WalletService so direct balance mutation attempts return a clear BusinessRuleException
            'initial_balance' => ['sometimes'],
            'cached_balance' => ['sometimes'],
            'balance' => ['sometimes'],
        ];
    }
}
