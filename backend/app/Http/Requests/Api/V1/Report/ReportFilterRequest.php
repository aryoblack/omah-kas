<?php

declare(strict_types=1);

namespace App\Http\Requests\Api\V1\Report;

use Illuminate\Foundation\Http\FormRequest;

class ReportFilterRequest extends FormRequest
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
            'period' => ['nullable', 'string', 'in:today,this_week,this_month,last_month,this_year,custom'],
            'year' => ['nullable', 'integer', 'min:2000', 'max:2100'],
            'month' => ['nullable', 'integer', 'min:1', 'max:12'],
            'date_from' => ['nullable', 'date'],
            'date_to' => ['nullable', 'date', 'after_or_equal:date_from'],
            'group_by' => ['nullable', 'string', 'in:day,month'],
            'type' => ['nullable', 'string', 'in:income,expense'],
            'wallet_id' => ['nullable'],
            'category_id' => ['nullable'],
            'member_user_id' => ['nullable', 'integer', 'exists:users,id'],
            'visibility' => ['nullable', 'string', 'in:shared,private'],
            'recent_limit' => ['nullable', 'integer', 'min:1', 'max:50'],
        ];
    }
}
