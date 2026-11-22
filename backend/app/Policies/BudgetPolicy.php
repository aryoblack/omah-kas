<?php

declare(strict_types=1);

namespace App\Policies;

use App\Models\Budget;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\User;

class BudgetPolicy
{
    public function viewAny(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('budget.view') ?? false;
    }

    public function view(User $user, Budget $budget): bool
    {
        return $this->getActiveMembership($user, $budget->family_id)?->hasPermission('budget.view') ?? false;
    }

    public function create(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('budget.manage') ?? false;
    }

    public function update(User $user, Budget $budget): bool
    {
        return $this->getActiveMembership($user, $budget->family_id)?->hasPermission('budget.manage') ?? false;
    }

    public function delete(User $user, Budget $budget): bool
    {
        return $this->update($user, $budget);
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
