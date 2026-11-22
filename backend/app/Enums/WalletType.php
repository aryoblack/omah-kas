<?php

declare(strict_types=1);

namespace App\Enums;

enum WalletType: string
{
    case CASH = 'cash';
    case BANK = 'bank';
    case E_WALLET = 'e-wallet';
    case SAVINGS = 'savings';
    case OTHER = 'other';

    public function label(): string
    {
        return match ($this) {
            self::CASH => 'Tunai',
            self::BANK => 'Rekening Bank',
            self::E_WALLET => 'Dompet Digital (E-Wallet)',
            self::SAVINGS => 'Tabungan',
            self::OTHER => 'Lainnya',
        };
    }
}
