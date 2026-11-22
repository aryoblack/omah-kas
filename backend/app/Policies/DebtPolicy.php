<?php

declare(strict_types=1);

namespace App\Policies;

use App\Models\Debt;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\User;

class DebtPolicy
{
    public function viewAny(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('debt.view') ?? false;
    }

    public function view(User $user, Debt $debt): bool
    {
        return $this->getActiveMembership($user, $debt->family_id)?->hasPermission('debt.view') ?? false;
    }

    public function create(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('debt.manage') ?? false;
    }

    public function update(User $user, Debt $debt): bool
    {
        return $this->getActiveMembership($user, $debt->family_id)?->hasPermission('debt.manage') ?? false;
    }

    private function getActiveMembership(User $user, Family|int $family): ?FamilyMember
    {
        $familyId = $family instanceof Family ? $family->id : $family;

        return FamilyMember::query()
            ->where('family_id', $familyId)
            ->where('user_id', $user->id)
            ->where('status', 'active')
            ->with('role.permissions')
            ->first();
    }
}
