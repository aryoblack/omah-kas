<?php

declare(strict_types=1);

namespace App\Policies;

use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\User;

class FamilyPolicy
{
    public function view(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('family.view') ?? false;
    }

    public function update(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('family.manage') ?? false;
    }

    public function viewMembers(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('member.view') ?? false;
    }

    public function manageMembers(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('member.manage') ?? false;
    }

    public function invite(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('member.manage') ?? false;
    }

    private function getActiveMembership(User $user, Family $family): ?FamilyMember
    {
        return FamilyMember::query()
            ->where('family_id', $family->id)
            ->where('user_id', $user->id)
            ->where('status', 'active')
            ->with('role.permissions')
            ->first();
    }
}
