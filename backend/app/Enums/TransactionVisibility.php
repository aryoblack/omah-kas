<?php

declare(strict_types=1);

namespace App\Enums;

enum TransactionVisibility: string
{
    case SHARED = 'shared';
    case PRIVATE = 'private';
}
