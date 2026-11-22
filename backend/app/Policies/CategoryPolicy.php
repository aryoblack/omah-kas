<?php

declare(strict_types=1);

namespace App\Policies;

use App\Models\Category;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\User;

class CategoryPolicy
{
    public function viewAny(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('category.view') ?? false;
    }

    public function view(User $user, Category $category, Family $family): bool
    {
        if ($category->family_id !== null && $category->family_id !== $family->id) {
            return false;
        }

        return $this->getActiveMembership($user, $family)?->hasPermission('category.view') ?? false;
    }

    public function create(User $user, Family $family): bool
    {
        return $this->getActiveMembership($user, $family)?->hasPermission('category.manage') ?? false;
    }

    public function update(User $user, Category $category, Family $family): bool
    {
        if ($category->family_id !== $family->id) {
            return false;
        }

        return $this->getActiveMembership($user, $family)?->hasPermission('category.manage') ?? false;
    }

    public function delete(User $user, Category $category, Family $family): bool
    {
        return $this->update($user, $category, $family);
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
