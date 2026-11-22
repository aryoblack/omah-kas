<?php

declare(strict_types=1);

namespace App\Policies;

use App\Enums\TransactionVisibility;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\Transaction;
use App\Models\User;

class TransactionPolicy
{
    public function viewAny(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('transaction.view_shared') ?? false;
    }

    public function view(User $user, Transaction $transaction): bool
    {
        $membership = $this->getActiveMembership($user, $transaction->family_id);

        if ($membership === null || ! $membership->hasPermission('transaction.view_shared')) {
            return false;
        }

        if ($transaction->visibility === TransactionVisibility::PRIVATE) {
            return $transaction->owner_user_id === $user->id
                || $membership->hasPermission('transaction.view_private');
        }

        return true;
    }

    public function create(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('transaction.create') ?? false;
    }

    public function update(User $user, Transaction $transaction): bool
    {
        $membership = $this->getActiveMembership($user, $transaction->family_id);

        if ($membership === null) {
            return false;
        }

        if ($transaction->visibility === TransactionVisibility::PRIVATE) {
            if ($transaction->owner_user_id !== $user->id && ! $membership->hasPermission('transaction.view_private')) {
                return false;
            }
        }

        if ($membership->hasPermission('transaction.update_any')) {
            return true;
        }

        return $membership->hasPermission('transaction.update_own')
            && ($transaction->created_by_user_id === $user->id || $transaction->owner_user_id === $user->id);
    }

    public function delete(User $user, Transaction $transaction): bool
    {
        $membership = $this->getActiveMembership($user, $transaction->family_id);

        if ($membership === null) {
            return false;
        }

        if ($transaction->visibility === TransactionVisibility::PRIVATE) {
            if ($transaction->owner_user_id !== $user->id && ! $membership->hasPermission('transaction.view_private')) {
                return false;
            }
        }

        if ($membership->hasPermission('transaction.delete_any')) {
            return true;
        }

        return $membership->hasPermission('transaction.delete_own')
            && ($transaction->created_by_user_id === $user->id || $transaction->owner_user_id === $user->id);
    }

    public function restore(User $user, Transaction $transaction): bool
    {
        return $this->delete($user, $transaction);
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
