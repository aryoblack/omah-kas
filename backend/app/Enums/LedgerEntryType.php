<?php

declare(strict_types=1);

namespace App\Enums;

enum LedgerEntryType: string
{
    case INITIAL_BALANCE = 'initial_balance';
    case INCOME = 'income';
    case EXPENSE = 'expense';
    case TRANSFER_OUT = 'transfer_out';
    case TRANSFER_IN = 'transfer_in';
    case REVERSAL = 'reversal';
    case ADJUSTMENT = 'adjustment';
}
