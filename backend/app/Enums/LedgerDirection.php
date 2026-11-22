<?php

declare(strict_types=1);

namespace App\Enums;

enum LedgerDirection: string
{
    case CREDIT = 'credit';
    case DEBIT = 'debit';

    public function opposite(): self
    {
        return match ($this) {
            self::CREDIT => self::DEBIT,
            self::DEBIT => self::CREDIT,
        };
    }
}
