<?php

declare(strict_types=1);

namespace App\Enums;

enum FamilyRoleSlug: string
{
    case OWNER = 'owner';
    case ADMIN = 'admin';
    case MEMBER = 'member';
    case VIEWER = 'viewer';

    public function label(): string
    {
        return match ($this) {
            self::OWNER => 'Pemilik Keluarga',
            self::ADMIN => 'Pengelola Keluarga',
            self::MEMBER => 'Anggota Keluarga',
            self::VIEWER => 'Pengamat (Read-Only)',
        };
    }
}
