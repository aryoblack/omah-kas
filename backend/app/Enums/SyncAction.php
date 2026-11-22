<?php

declare(strict_types=1);

namespace App\Enums;

enum SyncAction: string
{
    case UPSERT = 'upsert';
    case DELETE = 'delete';
}
