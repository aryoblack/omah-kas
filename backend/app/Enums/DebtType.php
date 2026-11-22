<?php

declare(strict_types=1);

namespace App\Enums;

enum DebtType: string
{
    case PAYABLE = 'payable';
    case RECEIVABLE = 'receivable';
}
