<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Category\StoreCategoryRequest;
use App\Http\Requests\Api\V1\Category\UpdateCategoryRequest;
use App\Http\Resources\Api\V1\CategoryResource;
use App\Http\Responses\ApiResponse;
use App\Models\Category;
use App\Models\Family;
use App\Models\User;
use App\Services\CategoryService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;

class CategoryController extends Controller
{
    public function __construct(
        private readonly CategoryService $categoryService
    ) {}

    public function index(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('viewAny', [Category::class, $family]);

        $perPage = min(max((int) $request->query('per_page', 25), 1), 100);
        $paginator = $this->categoryService->paginateForFamily(
            family: $family,
            filters: $request->only(['type', 'is_system', 'search']),
            perPage: $perPage
        );

        return ApiResponse::success(
            data: CategoryResource::collection($paginator),
            message: 'Daftar kategori berhasil dimuat.'
        );
    }

    public function store(StoreCategoryRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        Gate::forUser($user)->authorize('create', [Category::class, $family]);

        $category = $this->categoryService->createCategory($user, $family, $request->validated(), $request);

        return ApiResponse::created(
            data: new CategoryResource($category),
            message: 'Kategori baru berhasil dibuat.'
        );
    }

    public function show(Request $request, string $categoryId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $category = $this->categoryService->findInFamilyOrFail($family, $categoryId);

        Gate::forUser($user)->authorize('view', [$category, $family]);

        return ApiResponse::success(
            data: new CategoryResource($category),
            message: 'Detail kategori berhasil dimuat.'
        );
    }

    public function update(UpdateCategoryRequest $request, string $categoryId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $category = $this->categoryService->findInFamilyOrFail($family, $categoryId);

        Gate::forUser($user)->authorize('update', [$category, $family]);

        $updated = $this->categoryService->updateCategory(
            actor: $user,
            family: $family,
            category: $category,
            data: $request->validated(),
            request: $request
        );

        return ApiResponse::success(
            data: new CategoryResource($updated),
            message: 'Kategori berhasil diperbarui.'
        );
    }

    public function destroy(Request $request, string $categoryId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        /** @var Family $family */
        $family = $request->attributes->get('active_family');

        $category = $this->categoryService->findInFamilyOrFail($family, $categoryId);

        Gate::forUser($user)->authorize('delete', [$category, $family]);

        $this->categoryService->deleteCategory($user, $family, $category, $request);

        return ApiResponse::success(
            message: 'Kategori berhasil dihapus.'
        );
    }
}
