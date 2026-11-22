<?php

declare(strict_types=1);

namespace App\Services;

use App\Exceptions\BusinessRuleException;
use App\Models\BudgetDetail;
use App\Models\Category;
use App\Models\Family;
use App\Models\Transaction;
use App\Models\User;
use Illuminate\Contracts\Pagination\LengthAwarePaginator;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;

class CategoryService
{
    public function __construct(
        private readonly FamilyService $familyService,
        private readonly AuditLogService $auditLog
    ) {}

    /**
     * @param  array<string, mixed>  $filters
     */
    public function paginateForFamily(
        Family $family,
        array $filters = [],
        int $perPage = 25
    ): LengthAwarePaginator {
        $this->ensureFamilyHasCategories($family);

        $query = Category::query()
            ->forFamily($family)
            ->with(['parent', 'children']);

        if (isset($filters['type']) && $filters['type'] !== '') {
            $query->where('type', (string) $filters['type']);
        }

        if (array_key_exists('is_system', $filters) && $filters['is_system'] !== null && $filters['is_system'] !== '') {
            $isSystem = filter_var($filters['is_system'], FILTER_VALIDATE_BOOLEAN, FILTER_NULL_ON_FAILURE);
            if ($isSystem !== null) {
                $query->where('is_system', $isSystem);
            }
        }

        if (isset($filters['search']) && trim((string) $filters['search']) !== '') {
            $search = trim((string) $filters['search']);
            $query->where('name', 'like', "%{$search}%");
        }

        return $query
            ->orderBy('type')
            ->orderBy('sort_order')
            ->orderBy('name')
            ->orderBy('id')
            ->paginate($perPage);
    }

    public function findInFamilyOrFail(Family $family, string|int $identifier): Category
    {
        $query = Category::query()
            ->forFamily($family)
            ->with(['parent', 'children']);

        if (is_numeric($identifier) && ctype_digit((string) $identifier)) {
            $category = $query->where('id', (int) $identifier)->first();
        } else {
            $category = $query->where('uuid', (string) $identifier)->first();
        }

        if ($category === null) {
            throw new BusinessRuleException(
                message: 'Kategori tidak ditemukan di keluarga ini.',
                errorCode: 'CATEGORY_NOT_FOUND',
                statusCode: 404
            );
        }

        return $category;
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function createCategory(
        User $actor,
        Family $family,
        array $data,
        ?Request $request = null
    ): Category {
        $name = trim((string) $data['name']);
        $type = (string) $data['type'];

        $duplicateExists = Category::query()
            ->forFamily($family)
            ->where('type', $type)
            ->whereRaw('LOWER(name) = ?', [strtolower($name)])
            ->exists();

        if ($duplicateExists) {
            throw new BusinessRuleException(
                message: 'Kategori dengan nama dan tipe tersebut sudah ada di keluarga ini.',
                errorCode: 'DUPLICATE_CATEGORY_NAME',
                statusCode: 422
            );
        }

        $parentId = null;
        if (! empty($data['parent_id'])) {
            $parent = $this->findInFamilyOrFail($family, $data['parent_id']);
            if ($parent->type->value !== $type) {
                throw new BusinessRuleException(
                    message: 'Kategori induk harus memiliki tipe yang sama (income atau expense).',
                    errorCode: 'CATEGORY_PARENT_TYPE_MISMATCH',
                    statusCode: 422
                );
            }
            $parentId = $parent->id;
        }

        return DB::transaction(function () use ($actor, $family, $data, $name, $type, $parentId, $request): Category {
            $category = Category::query()->create([
                'uuid' => $data['uuid'] ?? null,
                'family_id' => $family->id,
                'parent_id' => $parentId,
                'name' => $name,
                'type' => $type,
                'icon' => $data['icon'] ?? ($type === 'income' ? 'payments' : 'shopping_bag'),
                'color' => $data['color'] ?? ($type === 'income' ? '#16A34A' : '#DC2626'),
                'is_system' => false,
                'sort_order' => (int) ($data['sort_order'] ?? 50),
                'revision' => 1,
            ]);

            $this->auditLog->record(
                action: 'category.created',
                auditable: $category,
                user: $actor,
                family: $family,
                newValues: [
                    'name' => $category->name,
                    'type' => $category->type->value,
                ],
                request: $request
            );

            return $category->load(['parent', 'children']);
        });
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function updateCategory(
        User $actor,
        Family $family,
        Category $category,
        array $data,
        ?Request $request = null
    ): Category {
        if (isset($data['type']) && $data['type'] !== $category->type->value) {
            if ($category->is_system) {
                throw new BusinessRuleException(
                    message: 'Tipe kategori bawaan sistem tidak dapat diubah.',
                    errorCode: 'SYSTEM_CATEGORY_TYPE_IMMUTABLE',
                    statusCode: 422
                );
            }

            $hasTransactions = Transaction::withTrashed()
                ->where('category_id', $category->id)
                ->exists();

            if ($hasTransactions) {
                throw new BusinessRuleException(
                    message: 'Tipe kategori yang sudah memiliki transaksi tidak dapat diubah.',
                    errorCode: 'CATEGORY_IN_USE',
                    statusCode: 422
                );
            }
        }

        if (isset($data['name'])) {
            $newName = trim((string) $data['name']);
            $targetType = (string) ($data['type'] ?? $category->type->value);

            $duplicateExists = Category::query()
                ->forFamily($family)
                ->where('type', $targetType)
                ->where('id', '!=', $category->id)
                ->whereRaw('LOWER(name) = ?', [strtolower($newName)])
                ->exists();

            if ($duplicateExists) {
                throw new BusinessRuleException(
                    message: 'Kategori dengan nama dan tipe tersebut sudah ada di keluarga ini.',
                    errorCode: 'DUPLICATE_CATEGORY_NAME',
                    statusCode: 422
                );
            }
        }

        return DB::transaction(function () use ($actor, $family, $category, $data, $request): Category {
            $oldValues = $category->only(['name', 'type', 'icon', 'color', 'sort_order']);

            if (isset($data['name'])) {
                $category->name = trim((string) $data['name']);
            }
            if (isset($data['type'])) {
                $category->type = (string) $data['type'];
            }
            if (array_key_exists('icon', $data)) {
                $category->icon = $data['icon'];
            }
            if (array_key_exists('color', $data)) {
                $category->color = $data['color'];
            }
            if (array_key_exists('sort_order', $data) && $data['sort_order'] !== null) {
                $category->sort_order = (int) $data['sort_order'];
            }

            $category->revision = $category->revision + 1;
            $category->save();

            $this->auditLog->record(
                action: 'category.updated',
                auditable: $category,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                newValues: $category->only(['name', 'type', 'icon', 'color', 'sort_order']),
                request: $request
            );

            return $category->fresh(['parent', 'children']);
        });
    }

    public function deleteCategory(User $actor, Family $family, Category $category, ?Request $request = null): void
    {
        if ($category->is_system) {
            throw new BusinessRuleException(
                message: 'Kategori bawaan sistem tidak dapat dihapus.',
                errorCode: 'CANNOT_DELETE_SYSTEM_CATEGORY',
                statusCode: 422
            );
        }

        $inUseByTransactions = Transaction::withTrashed()
            ->where('category_id', $category->id)
            ->exists();

        $inUseByBudgets = BudgetDetail::withTrashed()
            ->where('category_id', $category->id)
            ->exists();

        if ($inUseByTransactions || $inUseByBudgets) {
            throw new BusinessRuleException(
                message: 'Kategori yang sedang digunakan oleh transaksi atau anggaran tidak dapat dihapus.',
                errorCode: 'CATEGORY_IN_USE',
                statusCode: 422
            );
        }

        DB::transaction(function () use ($actor, $family, $category, $request): void {
            $category->increment('revision');
            $category->delete();

            $this->auditLog->record(
                action: 'category.deleted',
                auditable: $category,
                user: $actor,
                family: $family,
                oldValues: ['name' => $category->name, 'type' => $category->type->value],
                request: $request
            );
        });
    }

    private function ensureFamilyHasCategories(Family $family): void
    {
        if (Category::query()->forFamily($family)->exists()) {
            return;
        }

        $this->familyService->ensureSystemRolesAndCategoriesSeeded();

        $systemCategories = Category::query()
            ->whereNull('family_id')
            ->where('is_system', true)
            ->orderBy('sort_order')
            ->get();

        foreach ($systemCategories as $systemCat) {
            Category::query()->firstOrCreate(
                [
                    'family_id' => $family->id,
                    'type' => $systemCat->type->value,
                    'name' => $systemCat->name,
                ],
                [
                    'icon' => $systemCat->icon,
                    'color' => $systemCat->color,
                    'is_system' => true,
                    'sort_order' => $systemCat->sort_order,
                ]
            );
        }
    }
}
