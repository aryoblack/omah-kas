<?php

declare(strict_types=1);

namespace App\Policies;

use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\SavingsGoal;
use App\Models\User;

class SavingsGoalPolicy
{
    public function viewAny(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('savings.view') ?? false;
    }

    public function view(User $user, SavingsGoal $goal): bool
    {
        return $this->getActiveMembership($user, $goal->family_id)?->hasPermission('savings.view') ?? false;
    }

    public function create(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('savings.manage') ?? false;
    }

    public function update(User $user, SavingsGoal $goal): bool
    {
        return $this->getActiveMembership($user, $goal->family_id)?->hasPermission('savings.manage') ?? false;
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
