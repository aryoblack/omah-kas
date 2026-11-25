<?php

declare(strict_types=1);

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Http\Requests\Api\V1\Family\AcceptFamilyInvitationRequest;
use App\Http\Requests\Api\V1\Family\InviteFamilyMemberRequest;
use App\Http\Requests\Api\V1\Family\ResetFamilyDataRequest;
use App\Http\Requests\Api\V1\Family\ResetPersonalDataRequest;
use App\Http\Requests\Api\V1\Family\StoreFamilyRequest;
use App\Http\Requests\Api\V1\Family\UpdateFamilyMemberRequest;
use App\Http\Requests\Api\V1\Family\UpdateFamilyRequest;
use App\Http\Resources\Api\V1\FamilyInvitationResource;
use App\Http\Resources\Api\V1\FamilyMemberResource;
use App\Http\Resources\Api\V1\FamilyResource;
use App\Http\Resources\Api\V1\FamilyRoleResource;
use App\Http\Responses\ApiResponse;
use App\Models\FamilyMember;
use App\Models\FamilyRole;
use App\Models\User;
use App\Services\FamilyService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Gate;

class FamilyController extends Controller
{
    public function __construct(
        private readonly FamilyService $familyService
    ) {}

    public function index(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $families = $this->familyService->listUserFamilies($user);

        return ApiResponse::success(
            data: FamilyResource::collection($families),
            message: 'Daftar keluarga berhasil dimuat.'
        );
    }

    public function store(StoreFamilyRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $family = $this->familyService->createFamily($user, $request->validated(), $request);

        return ApiResponse::created(
            data: new FamilyResource($family),
            message: 'Keluarga baru berhasil dibuat.'
        );
    }

    public function show(Request $request, string $id): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $family = $this->familyService->findFamilyByIdentifierOrFail($id);

        Gate::forUser($user)->authorize('view', $family);

        $family->load([
            'owner',
            'members' => function ($q): void {
                $q->where('status', 'active')->with(['user', 'role.permissions']);
            },
        ])->loadCount([
            'members as active_members_count' => fn ($q) => $q->where('status', 'active'),
        ]);

        return ApiResponse::success(
            data: new FamilyResource($family),
            message: 'Detail keluarga berhasil dimuat.'
        );
    }

    public function update(UpdateFamilyRequest $request, string $id): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $family = $this->familyService->findFamilyByIdentifierOrFail($id);

        Gate::forUser($user)->authorize('update', $family);

        $updated = $this->familyService->updateFamily($user, $family, $request->validated(), $request);

        return ApiResponse::success(
            data: new FamilyResource($updated),
            message: 'Pengaturan keluarga berhasil diperbarui.'
        );
    }

    public function switchFamily(Request $request, string $id): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $family = $this->familyService->findFamilyByIdentifierOrFail($id);

        Gate::forUser($user)->authorize('view', $family);

        $membership = $this->familyService->switchActiveFamily($user, $family, $request);

        return ApiResponse::success(
            data: [
                'default_family_id' => $family->id,
                'family' => new FamilyResource($family->load('owner')),
                'membership' => new FamilyMemberResource($membership),
            ],
            message: 'Keluarga aktif berhasil diganti.'
        );
    }

    public function members(Request $request, string $id): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $family = $this->familyService->findFamilyByIdentifierOrFail($id);

        Gate::forUser($user)->authorize('viewMembers', $family);

        $members = FamilyMember::query()
            ->where('family_id', $family->id)
            ->where('status', 'active')
            ->with(['user', 'role.permissions'])
            ->orderBy('id')
            ->get();

        return ApiResponse::success(
            data: FamilyMemberResource::collection($members),
            message: 'Daftar anggota keluarga berhasil dimuat.'
        );
    }

    public function updateMember(UpdateFamilyMemberRequest $request, string $id, string $memberId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $family = $this->familyService->findFamilyByIdentifierOrFail($id);

        Gate::forUser($user)->authorize('manageMembers', $family);

        $targetMember = $this->findMemberInFamilyOrFail($family->id, $memberId);

        $updated = $this->familyService->updateMemberRoleAndPermissions(
            actor: $user,
            family: $family,
            targetMember: $targetMember,
            data: $request->validated(),
            request: $request
        );

        return ApiResponse::success(
            data: new FamilyMemberResource($updated),
            message: 'Peran dan hak akses anggota berhasil diperbarui.'
        );
    }

    public function removeMember(Request $request, string $id, string $memberId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $family = $this->familyService->findFamilyByIdentifierOrFail($id);

        Gate::forUser($user)->authorize('manageMembers', $family);

        $targetMember = $this->findMemberInFamilyOrFail($family->id, $memberId);

        $this->familyService->removeMember($user, $family, $targetMember, $request);

        return ApiResponse::success(
            message: 'Anggota berhasil dikeluarkan dari keluarga.'
        );
    }

    public function invite(InviteFamilyMemberRequest $request, string $id): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $family = $this->familyService->findFamilyByIdentifierOrFail($id);

        Gate::forUser($user)->authorize('invite', $family);

        $result = $this->familyService->createInvitation($user, $family, $request->validated(), $request);

        return ApiResponse::created(
            data: new FamilyInvitationResource($result['invitation'], $result['plain_code']),
            message: 'Undangan anggota keluarga berhasil dibuat.'
        );
    }

    public function acceptInvitation(AcceptFamilyInvitationRequest $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();

        $membership = $this->familyService->acceptInvitation(
            user: $user,
            plainCode: (string) $request->validated('invitation_code'),
            request: $request
        );

        return ApiResponse::success(
            data: new FamilyMemberResource($membership),
            message: 'Berhasil bergabung ke keluarga.'
        );
    }

    public function roles(Request $request, string $id): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $family = $this->familyService->findFamilyByIdentifierOrFail($id);

        Gate::forUser($user)->authorize('view', $family);

        $this->familyService->ensureSystemRolesAndCategoriesSeeded();

        $roles = FamilyRole::query()
            ->where(function ($q) use ($family): void {
                $q->whereNull('family_id')->orWhere('family_id', $family->id);
            })
            ->with('permissions')
            ->orderBy('id')
            ->get();

        return ApiResponse::success(
            data: FamilyRoleResource::collection($roles),
            message: 'Daftar peran dan hak akses keluarga berhasil dimuat.'
        );
    }

    public function resetFamily(ResetFamilyDataRequest $request, string $id): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $family = $this->familyService->findFamilyByIdentifierOrFail($id);

        $result = $this->familyService->resetFamilyData(
            actor: $user,
            family: $family,
            mode: (string) $request->validated('mode'),
            password: (string) $request->validated('password'),
            request: $request
        );

        return ApiResponse::success(
            data: $result,
            message: 'Data pembukuan keluarga berhasil direset.'
        );
    }

    public function resetPersonalData(ResetPersonalDataRequest $request, string $id): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $family = $this->familyService->findFamilyByIdentifierOrFail($id);

        $result = $this->familyService->resetPersonalData(
            actor: $user,
            family: $family,
            password: (string) $request->validated('password'),
            request: $request
        );

        return ApiResponse::success(
            data: $result,
            message: 'Data keuangan pribadi Anda berhasil direset.'
        );
    }

    private function findMemberInFamilyOrFail(int $familyId, string $identifier): FamilyMember
    {
        $query = FamilyMember::query()
            ->where('family_id', $familyId)
            ->where('status', 'active')
            ->with(['user', 'role.permissions']);

        if (ctype_digit($identifier)) {
            $member = $query->where('id', (int) $identifier)->first();
        } else {
            $member = $query->where('uuid', $identifier)->first();
        }

        if ($member === null) {
            abort(404);
        }

        return $member;
    }
}
