<?php

declare(strict_types=1);

namespace App\Policies;

use App\Models\Bill;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\User;

class BillPolicy
{
    public function viewAny(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('bill.view') ?? false;
    }

    public function view(User $user, Bill $bill): bool
    {
        return $this->getActiveMembership($user, $bill->family_id)?->hasPermission('bill.view') ?? false;
    }

    public function create(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('bill.manage') ?? false;
    }

    public function update(User $user, Bill $bill): bool
    {
        return $this->getActiveMembership($user, $bill->family_id)?->hasPermission('bill.manage') ?? false;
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
