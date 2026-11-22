<?php

declare(strict_types=1);

namespace App\Policies;

use App\Enums\TransactionVisibility;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\User;
use App\Models\Wallet;

class WalletPolicy
{
    public function viewAny(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('wallet.view') ?? false;
    }

    public function view(User $user, Wallet $wallet): bool
    {
        $membership = $this->getActiveMembership($user, $wallet->family_id);

        if ($membership === null || ! $membership->hasPermission('wallet.view')) {
            return false;
        }

        if ($wallet->visibility === TransactionVisibility::PRIVATE) {
            return $wallet->owner_user_id === $user->id
                || $membership->hasPermission('transaction.view_private');
        }

        return true;
    }

    public function create(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('wallet.manage') ?? false;
    }

    public function update(User $user, Wallet $wallet): bool
    {
        $membership = $this->getActiveMembership($user, $wallet->family_id);

        if ($membership === null || ! $membership->hasPermission('wallet.manage')) {
            return false;
        }

        if ($wallet->visibility === TransactionVisibility::PRIVATE) {
            return $wallet->owner_user_id === $user->id
                || $membership->hasPermission('transaction.view_private');
        }

        return true;
    }

    public function delete(User $user, Wallet $wallet): bool
    {
        return $this->update($user, $wallet);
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
