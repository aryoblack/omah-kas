<?php

declare(strict_types=1);

namespace App\Services;

use App\Enums\FamilyRoleSlug;
use App\Exceptions\BusinessRuleException;
use App\Models\Bill;
use App\Models\Budget;
use App\Models\BudgetDetail;
use App\Models\Category;
use App\Models\Debt;
use App\Models\DebtPayment;
use App\Models\Family;
use App\Models\FamilyInvitation;
use App\Models\FamilyMember;
use App\Models\FamilyRole;
use App\Models\IdempotencyKey;
use App\Models\RecurringTransaction;
use App\Models\SavingsEntry;
use App\Models\SavingsGoal;
use App\Models\SyncCursor;
use App\Models\SyncOperation;
use App\Models\Transaction;
use App\Models\TransactionAttachment;
use App\Models\User;
use App\Models\Wallet;
use App\Models\WalletEntry;
use Database\Seeders\DefaultCategorySeeder;
use Database\Seeders\FamilyRolePermissionSeeder;
use Illuminate\Http\Request;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

class FamilyService
{
    public function __construct(
        private readonly AuditLogService $auditLog
    ) {}

    public function ensureSystemRolesAndCategoriesSeeded(): void
    {
        if (FamilyRole::query()->whereNull('family_id')->where('is_system', true)->count() < 4) {
            app(FamilyRolePermissionSeeder::class)->run();
        }

        if (Category::query()->whereNull('family_id')->where('is_system', true)->count() === 0) {
            app(DefaultCategorySeeder::class)->run();
        }
    }

    /**
     * @return Collection<int, Family>
     */
    public function listUserFamilies(User $user): Collection
    {
        return Family::query()
            ->whereHas('members', function ($query) use ($user): void {
                $query->where('user_id', $user->id)
                    ->where('status', 'active')
                    ->whereNull('deleted_at');
            })
            ->with([
                'owner',
                'members' => function ($query) use ($user): void {
                    $query->where('user_id', $user->id)
                        ->where('status', 'active')
                        ->with('role.permissions');
                },
            ])
            ->withCount([
                'members as active_members_count' => function ($query): void {
                    $query->where('status', 'active');
                },
            ])
            ->orderBy('id')
            ->get();
    }

    public function findFamilyByIdentifierOrFail(string|int $identifier): Family
    {
        $query = Family::query();

        if (is_numeric($identifier) && ctype_digit((string) $identifier)) {
            $family = $query->where('id', (int) $identifier)->first();
        } else {
            $family = $query->where('uuid', (string) $identifier)->first();
        }

        if ($family === null) {
            throw new BusinessRuleException(
                message: 'Keluarga yang diminta tidak ditemukan.',
                errorCode: 'FAMILY_NOT_FOUND',
                statusCode: 404
            );
        }

        return $family;
    }

    public function getActiveMembership(User $user, Family $family): ?FamilyMember
    {
        return FamilyMember::query()
            ->where('family_id', $family->id)
            ->where('user_id', $user->id)
            ->where('status', 'active')
            ->with('role.permissions')
            ->first();
    }

    public function getActiveMembershipOrFail(User $user, Family $family): FamilyMember
    {
        $membership = $this->getActiveMembership($user, $family);

        if ($membership === null) {
            throw new BusinessRuleException(
                message: 'Anda bukan anggota aktif dari keluarga ini.',
                errorCode: 'FORBIDDEN_FAMILY_ACCESS',
                statusCode: 403
            );
        }

        return $membership;
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function createFamily(User $owner, array $data, ?Request $request = null): Family
    {
        $this->ensureSystemRolesAndCategoriesSeeded();

        return DB::transaction(function () use ($owner, $data, $request): Family {
            $family = Family::query()->create([
                'name' => trim((string) $data['name']),
                'description' => isset($data['description']) ? trim((string) $data['description']) : null,
                'currency_code' => strtoupper((string) ($data['currency_code'] ?? config('app.currency', 'IDR'))),
                'timezone' => (string) ($data['timezone'] ?? config('app.timezone', 'Asia/Jakarta')),
                'owner_user_id' => $owner->id,
            ]);

            $ownerRole = FamilyRole::query()
                ->whereNull('family_id')
                ->where('slug', FamilyRoleSlug::OWNER->value)
                ->firstOrFail();

            FamilyMember::query()->create([
                'family_id' => $family->id,
                'user_id' => $owner->id,
                'family_role_id' => $ownerRole->id,
                'role_slug' => FamilyRoleSlug::OWNER->value,
                'status' => 'active',
                'joined_at' => now(),
            ]);

            $this->seedFamilyDefaultCategories($family);

            if ($owner->default_family_id === null || ! empty($data['set_as_default'])) {
                $owner->forceFill(['default_family_id' => $family->id])->save();
            }

            $this->auditLog->record(
                action: 'family.created',
                auditable: $family,
                user: $owner,
                family: $family,
                newValues: [
                    'name' => $family->name,
                    'currency_code' => $family->currency_code,
                    'timezone' => $family->timezone,
                ],
                request: $request
            );

            return $family->load(['owner', 'members.user', 'members.role.permissions']);
        });
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function updateFamily(User $actor, Family $family, array $data, ?Request $request = null): Family
    {
        return DB::transaction(function () use ($actor, $family, $data, $request): Family {
            $oldValues = $family->only(['name', 'description', 'currency_code', 'timezone']);

            $family->fill(array_filter([
                'name' => isset($data['name']) ? trim((string) $data['name']) : null,
                'description' => array_key_exists('description', $data) ? $data['description'] : $family->description,
                'currency_code' => isset($data['currency_code']) ? strtoupper((string) $data['currency_code']) : null,
                'timezone' => $data['timezone'] ?? null,
            ], fn ($val) => $val !== null));

            if (array_key_exists('description', $data) && $data['description'] === null) {
                $family->description = null;
            }

            $family->save();

            $this->auditLog->record(
                action: 'family.updated',
                auditable: $family,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                newValues: $family->only(['name', 'description', 'currency_code', 'timezone']),
                request: $request
            );

            return $family->fresh(['owner', 'members.user', 'members.role.permissions']);
        });
    }

    public function switchActiveFamily(User $user, Family $family, ?Request $request = null): FamilyMember
    {
        $membership = $this->getActiveMembershipOrFail($user, $family);

        $user->forceFill(['default_family_id' => $family->id])->save();

        $this->auditLog->record(
            action: 'family.switched',
            auditable: $family,
            user: $user,
            family: $family,
            newValues: ['default_family_id' => $family->id],
            request: $request
        );

        return $membership;
    }

    /**
     * @param  array<string, mixed>  $data
     * @return array{invitation: FamilyInvitation, plain_code: string}
     */
    public function createInvitation(User $actor, Family $family, array $data, ?Request $request = null): array
    {
        $this->ensureSystemRolesAndCategoriesSeeded();

        $roleSlug = (string) ($data['role'] ?? FamilyRoleSlug::MEMBER->value);
        if ($roleSlug === FamilyRoleSlug::OWNER->value) {
            throw new BusinessRuleException(
                message: 'Tidak dapat mengundang anggota baru langsung sebagai Owner.',
                errorCode: 'INVALID_INVITATION_ROLE',
                statusCode: 422
            );
        }

        $role = FamilyRole::query()
            ->where(function ($q) use ($family): void {
                $q->where('family_id', $family->id)->orWhereNull('family_id');
            })
            ->where('slug', $roleSlug)
            ->orderByDesc('family_id')
            ->first();

        if ($role === null) {
            throw new BusinessRuleException(
                message: 'Peran keluarga yang dipilih tidak valid.',
                errorCode: 'ROLE_NOT_FOUND',
                statusCode: 422
            );
        }

        $email = isset($data['email']) && $data['email'] !== '' ? strtolower(trim((string) $data['email'])) : null;

        if ($email !== null) {
            $alreadyMember = FamilyMember::query()
                ->where('family_id', $family->id)
                ->where('status', 'active')
                ->whereHas('user', fn ($q) => $q->where('email', $email))
                ->exists();

            if ($alreadyMember) {
                throw new BusinessRuleException(
                    message: 'Pengguna dengan email tersebut sudah menjadi anggota aktif keluarga ini.',
                    errorCode: 'ALREADY_FAMILY_MEMBER',
                    statusCode: 422
                );
            }
        }

        $expiresInHours = (int) ($data['expires_in_hours'] ?? 72);

        return DB::transaction(function () use ($actor, $family, $role, $email, $expiresInHours, $request): array {
            $plainCode = 'FF-'.strtoupper(Str::random(4)).'-'.strtoupper(Str::random(4));
            $codeHash = hash('sha256', $plainCode);

            $invitation = FamilyInvitation::query()->create([
                'family_id' => $family->id,
                'invited_by_user_id' => $actor->id,
                'family_role_id' => $role->id,
                'email' => $email,
                'invitation_code_hash' => $codeHash,
                'code_prefix' => substr($plainCode, 0, 7),
                'status' => 'pending',
                'expires_at' => now()->addHours($expiresInHours),
            ]);

            $this->auditLog->record(
                action: 'family.invitation_created',
                auditable: $invitation,
                user: $actor,
                family: $family,
                newValues: [
                    'email' => $email,
                    'role_slug' => $role->slug,
                    'code_prefix' => $invitation->code_prefix,
                    'expires_at' => $invitation->expires_at->toIso8601String(),
                ],
                request: $request
            );

            return [
                'invitation' => $invitation->load(['role', 'invitedBy']),
                'plain_code' => $plainCode,
            ];
        });
    }

    public function acceptInvitation(User $user, string $plainCode, ?Request $request = null): FamilyMember
    {
        $normalizedCode = strtoupper(trim($plainCode));
        $codeHash = hash('sha256', $normalizedCode);

        return DB::transaction(function () use ($user, $codeHash, $request): FamilyMember {
            /** @var FamilyInvitation|null $invitation */
            $invitation = FamilyInvitation::query()
                ->where('invitation_code_hash', $codeHash)
                ->lockForUpdate()
                ->with(['family', 'role.permissions'])
                ->first();

            if ($invitation === null) {
                throw new BusinessRuleException(
                    message: 'Kode undangan tidak ditemukan atau tidak valid.',
                    errorCode: 'INVITATION_NOT_FOUND',
                    statusCode: 404
                );
            }

            if ($invitation->status !== 'pending') {
                throw new BusinessRuleException(
                    message: 'Kode undangan ini sudah pernah digunakan atau telah dibatalkan.',
                    errorCode: 'INVITATION_NOT_PENDING',
                    statusCode: 422
                );
            }

            if ($invitation->expires_at->isPast()) {
                $invitation->update(['status' => 'expired']);

                throw new BusinessRuleException(
                    message: 'Kode undangan telah kedaluwarsa.',
                    errorCode: 'INVITATION_EXPIRED',
                    statusCode: 422
                );
            }

            if ($invitation->email !== null && strtolower($user->email) !== strtolower($invitation->email)) {
                throw new BusinessRuleException(
                    message: 'Kode undangan ini dikhususkan untuk alamat email lain.',
                    errorCode: 'INVITATION_EMAIL_MISMATCH',
                    statusCode: 403
                );
            }

            $existingMember = FamilyMember::withTrashed()
                ->where('family_id', $invitation->family_id)
                ->where('user_id', $user->id)
                ->first();

            if ($existingMember !== null && $existingMember->status === 'active' && ! $existingMember->trashed()) {
                throw new BusinessRuleException(
                    message: 'Anda sudah terdaftar sebagai anggota aktif di keluarga ini.',
                    errorCode: 'ALREADY_FAMILY_MEMBER',
                    statusCode: 422
                );
            }

            if ($existingMember !== null) {
                $existingMember->restore();
                $existingMember->update([
                    'family_role_id' => $invitation->family_role_id,
                    'role_slug' => $invitation->role->slug,
                    'status' => 'active',
                    'joined_at' => now(),
                    'removed_at' => null,
                ]);
                $membership = $existingMember;
            } else {
                $membership = FamilyMember::query()->create([
                    'family_id' => $invitation->family_id,
                    'user_id' => $user->id,
                    'family_role_id' => $invitation->family_role_id,
                    'role_slug' => $invitation->role->slug,
                    'status' => 'active',
                    'joined_at' => now(),
                ]);
            }

            $invitation->update([
                'status' => 'accepted',
                'accepted_by_user_id' => $user->id,
                'accepted_at' => now(),
            ]);

            if ($user->default_family_id === null) {
                $user->forceFill(['default_family_id' => $invitation->family_id])->save();
            }

            $this->auditLog->record(
                action: 'family.invitation_accepted',
                auditable: $membership,
                user: $user,
                family: $invitation->family,
                newValues: [
                    'family_id' => $invitation->family_id,
                    'role_slug' => $membership->role_slug,
                ],
                request: $request
            );

            return $membership->load(['family', 'user', 'role.permissions']);
        });
    }

    /**
     * @param  array<string, mixed>  $data
     */
    public function updateMemberRoleAndPermissions(
        User $actor,
        Family $family,
        FamilyMember $targetMember,
        array $data,
        ?Request $request = null
    ): FamilyMember {
        if ($targetMember->family_id !== $family->id || $targetMember->status !== 'active') {
            throw new BusinessRuleException(
                message: 'Anggota keluarga tidak ditemukan.',
                errorCode: 'FAMILY_MEMBER_NOT_FOUND',
                statusCode: 404
            );
        }

        $actorMembership = $this->getActiveMembershipOrFail($actor, $family);

        if ($targetMember->role_slug === FamilyRoleSlug::OWNER->value && $targetMember->user_id === $family->owner_user_id) {
            if (isset($data['role']) && $data['role'] !== FamilyRoleSlug::OWNER->value) {
                throw new BusinessRuleException(
                    message: 'Peran pemilik utama keluarga (Owner) tidak dapat diturunkan.',
                    errorCode: 'CANNOT_DEMOTE_FAMILY_OWNER',
                    statusCode: 422
                );
            }
        }

        if ($actorMembership->role_slug !== FamilyRoleSlug::OWNER->value) {
            if ($targetMember->role_slug === FamilyRoleSlug::OWNER->value || ($data['role'] ?? null) === FamilyRoleSlug::OWNER->value) {
                throw new BusinessRuleException(
                    message: 'Hanya Owner yang dapat mengelola peran setingkat Owner.',
                    errorCode: 'FORBIDDEN_ROLE_ESCALATION',
                    statusCode: 403
                );
            }
        }

        return DB::transaction(function () use ($actor, $family, $targetMember, $data, $request): FamilyMember {
            $oldValues = [
                'role_slug' => $targetMember->role_slug,
                'custom_permissions_json' => $targetMember->custom_permissions_json,
            ];

            if (isset($data['role'])) {
                $role = FamilyRole::query()
                    ->where(function ($q) use ($family): void {
                        $q->where('family_id', $family->id)->orWhereNull('family_id');
                    })
                    ->where('slug', (string) $data['role'])
                    ->orderByDesc('family_id')
                    ->first();

                if ($role === null) {
                    throw new BusinessRuleException(
                        message: 'Peran yang dipilih tidak ditemukan.',
                        errorCode: 'ROLE_NOT_FOUND',
                        statusCode: 422
                    );
                }

                $targetMember->family_role_id = $role->id;
                $targetMember->role_slug = $role->slug;
            }

            if (array_key_exists('custom_permissions', $data)) {
                $targetMember->custom_permissions_json = $data['custom_permissions'];
            }

            $targetMember->save();

            $this->auditLog->record(
                action: 'family.member_updated',
                auditable: $targetMember,
                user: $actor,
                family: $family,
                oldValues: $oldValues,
                newValues: [
                    'role_slug' => $targetMember->role_slug,
                    'custom_permissions_json' => $targetMember->custom_permissions_json,
                ],
                request: $request
            );

            return $targetMember->fresh(['user', 'role.permissions']);
        });
    }

    public function removeMember(
        User $actor,
        Family $family,
        FamilyMember $targetMember,
        ?Request $request = null
    ): void {
        if ($targetMember->family_id !== $family->id || $targetMember->status !== 'active') {
            throw new BusinessRuleException(
                message: 'Anggota keluarga tidak ditemukan.',
                errorCode: 'FAMILY_MEMBER_NOT_FOUND',
                statusCode: 404
            );
        }

        if ($targetMember->user_id === $family->owner_user_id || $targetMember->role_slug === FamilyRoleSlug::OWNER->value) {
            throw new BusinessRuleException(
                message: 'Pemilik keluarga (Owner) tidak dapat dikeluarkan dari keluarga.',
                errorCode: 'CANNOT_REMOVE_FAMILY_OWNER',
                statusCode: 422
            );
        }

        $actorMembership = $this->getActiveMembershipOrFail($actor, $family);
        if ($actorMembership->role_slug !== FamilyRoleSlug::OWNER->value && $targetMember->role_slug === FamilyRoleSlug::ADMIN->value) {
            throw new BusinessRuleException(
                message: 'Hanya Owner yang dapat mengeluarkan anggota dengan peran Admin.',
                errorCode: 'FORBIDDEN_ADMIN_REMOVAL',
                statusCode: 403
            );
        }

        DB::transaction(function () use ($actor, $family, $targetMember, $request): void {
            $targetMember->update([
                'status' => 'removed',
                'removed_at' => now(),
            ]);
            $targetMember->delete();

            $targetUser = $targetMember->user;
            if ($targetUser !== null && $targetUser->default_family_id === $family->id) {
                $nextFamilyId = FamilyMember::query()
                    ->where('user_id', $targetUser->id)
                    ->where('status', 'active')
                    ->where('family_id', '!=', $family->id)
                    ->value('family_id');

                $targetUser->forceFill(['default_family_id' => $nextFamilyId])->save();
            }

            $this->auditLog->record(
                action: 'family.member_removed',
                auditable: $targetMember,
                user: $actor,
                family: $family,
                oldValues: ['status' => 'active'],
                newValues: ['status' => 'removed', 'removed_user_id' => $targetMember->user_id],
                request: $request
            );
        });
    }

    /**
     * Reset semua data keuangan keluarga (hanya Owner).
     *
     * @return array<string, mixed>
     */
    public function resetFamilyData(
        User $actor,
        Family $family,
        string $mode,
        string $password,
        ?Request $request = null
    ): array {
        if (! Hash::check($password, (string) $actor->password)) {
            throw new BusinessRuleException(
                message: 'Password konfirmasi tidak sesuai.',
                errorCode: 'INVALID_PASSWORD',
                statusCode: 422
            );
        }

        $membership = $this->getActiveMembershipOrFail($actor, $family);
        if ($family->owner_user_id !== $actor->id && $membership->role_slug !== FamilyRoleSlug::OWNER->value) {
            throw new BusinessRuleException(
                message: 'Hanya Owner keluarga yang dapat mereset pembukuan keluarga.',
                errorCode: 'FORBIDDEN_FAMILY_RESET',
                statusCode: 403
            );
        }

        $attachmentsToDelete = TransactionAttachment::withTrashed()
            ->where('family_id', $family->id)
            ->get(['disk', 'file_path']);

        $summary = DB::transaction(function () use ($actor, $family, $mode, $request): array {
            $deletedCounts = [
                'attachments' => TransactionAttachment::withTrashed()->where('family_id', $family->id)->forceDelete(),
                'savings_entries' => SavingsEntry::withTrashed()->where('family_id', $family->id)->forceDelete(),
                'savings_goals' => SavingsGoal::withTrashed()->where('family_id', $family->id)->forceDelete(),
                'debt_payments' => DebtPayment::withTrashed()->where('family_id', $family->id)->forceDelete(),
                'debts' => Debt::withTrashed()->where('family_id', $family->id)->forceDelete(),
                'budget_details' => BudgetDetail::withTrashed()->where('family_id', $family->id)->forceDelete(),
                'budgets' => Budget::withTrashed()->where('family_id', $family->id)->forceDelete(),
                'bills' => Bill::withTrashed()->where('family_id', $family->id)->forceDelete(),
                'recurring_transactions' => RecurringTransaction::withTrashed()->where('family_id', $family->id)->forceDelete(),
            ];

            WalletEntry::query()->where('family_id', $family->id)->update(['reversed_entry_id' => null]);
            $deletedCounts['wallet_entries'] = WalletEntry::query()->where('family_id', $family->id)->delete();
            $deletedCounts['transactions'] = Transaction::withTrashed()->where('family_id', $family->id)->forceDelete();

            SyncOperation::query()->where('family_id', $family->id)->delete();
            SyncCursor::query()->where('family_id', $family->id)->delete();
            IdempotencyKey::query()->where('family_id', $family->id)->delete();

            if ($mode === 'full') {
                $deletedCounts['wallets'] = Wallet::withTrashed()->where('family_id', $family->id)->forceDelete();
                Category::withTrashed()->where('family_id', $family->id)->update(['parent_id' => null]);
                $deletedCounts['categories'] = Category::withTrashed()->where('family_id', $family->id)->forceDelete();
                $this->ensureSystemRolesAndCategoriesSeeded();
                $this->seedFamilyDefaultCategories($family);
            } else {
                Wallet::withTrashed()
                    ->where('family_id', $family->id)
                    ->update([
                        'initial_balance' => '0.00',
                        'cached_balance' => '0.00',
                        'revision' => DB::raw('revision + 1'),
                    ]);
                $deletedCounts['wallets'] = 0;
                $deletedCounts['categories'] = 0;
            }

            $this->auditLog->record(
                action: 'family.data_reset',
                auditable: $family,
                user: $actor,
                family: $family,
                newValues: [
                    'mode' => $mode,
                    'deleted' => $deletedCounts,
                ],
                request: $request
            );

            return [
                'family_id' => $family->id,
                'mode' => $mode,
                'deleted' => $deletedCounts,
            ];
        });

        foreach ($attachmentsToDelete as $attachment) {
            Storage::disk((string) $attachment->disk)->delete((string) $attachment->file_path);
        }

        return $summary;
    }

    /**
     * Reset data keuangan pribadi (visibility = private) milik user di keluarga terkait.
     *
     * @return array<string, mixed>
     */
    public function resetPersonalData(
        User $actor,
        Family $family,
        string $password,
        ?Request $request = null
    ): array {
        if (! Hash::check($password, (string) $actor->password)) {
            throw new BusinessRuleException(
                message: 'Password konfirmasi tidak sesuai.',
                errorCode: 'INVALID_PASSWORD',
                statusCode: 422
            );
        }

        $this->getActiveMembershipOrFail($actor, $family);

        $privateTxIds = Transaction::withTrashed()
            ->where('family_id', $family->id)
            ->where('visibility', 'private')
            ->where('owner_user_id', $actor->id)
            ->pluck('id');

        $attachmentsToDelete = $privateTxIds->isEmpty()
            ? collect()
            : TransactionAttachment::withTrashed()
                ->where('family_id', $family->id)
                ->whereIn('transaction_id', $privateTxIds)
                ->get(['disk', 'file_path']);

        $summary = DB::transaction(function () use ($actor, $family, $privateTxIds, $request): array {
            $privateWalletIds = Wallet::withTrashed()
                ->where('family_id', $family->id)
                ->where('visibility', 'private')
                ->where('owner_user_id', $actor->id)
                ->pluck('id');

            $affectedSharedWalletIds = collect();
            $deletedTransactions = 0;
            $deletedAttachments = 0;

            if ($privateTxIds->isNotEmpty()) {
                $affectedSharedWalletIds = Transaction::withTrashed()
                    ->whereIn('id', $privateTxIds)
                    ->get(['wallet_id', 'destination_wallet_id'])
                    ->flatMap(fn (Transaction $t) => array_filter([$t->wallet_id, $t->destination_wallet_id]))
                    ->unique()
                    ->diff($privateWalletIds)
                    ->values();

                $deletedAttachments = TransactionAttachment::withTrashed()
                    ->where('family_id', $family->id)
                    ->whereIn('transaction_id', $privateTxIds)
                    ->forceDelete();

                SavingsEntry::withTrashed()
                    ->where('family_id', $family->id)
                    ->whereIn('transaction_id', $privateTxIds)
                    ->update(['transaction_id' => null]);

                DebtPayment::withTrashed()
                    ->where('family_id', $family->id)
                    ->whereIn('transaction_id', $privateTxIds)
                    ->update(['transaction_id' => null]);

                WalletEntry::query()
                    ->where('family_id', $family->id)
                    ->whereIn('transaction_id', $privateTxIds)
                    ->update(['reversed_entry_id' => null]);

                $deletedTransactions = WalletEntry::query()
                    ->where('family_id', $family->id)
                    ->whereIn('transaction_id', $privateTxIds)
                    ->delete();

                $deletedTransactions = Transaction::withTrashed()
                    ->whereIn('id', $privateTxIds)
                    ->forceDelete();
            }

            $deletedRecurring = RecurringTransaction::withTrashed()
                ->where('family_id', $family->id)
                ->where('visibility', 'private')
                ->where('created_by_user_id', $actor->id)
                ->forceDelete();

            $deletedWallets = 0;
            if ($privateWalletIds->isNotEmpty()) {
                SavingsGoal::withTrashed()
                    ->where('family_id', $family->id)
                    ->whereIn('linked_wallet_id', $privateWalletIds)
                    ->update(['linked_wallet_id' => null]);

                Bill::withTrashed()
                    ->where('family_id', $family->id)
                    ->whereIn('default_wallet_id', $privateWalletIds)
                    ->update(['default_wallet_id' => null]);

                RecurringTransaction::withTrashed()
                    ->where('family_id', $family->id)
                    ->where(function ($q) use ($privateWalletIds): void {
                        $q->whereIn('wallet_id', $privateWalletIds)
                            ->orWhereIn('destination_wallet_id', $privateWalletIds);
                    })
                    ->forceDelete();

                foreach ($privateWalletIds as $walletId) {
                    $hasRemainingTx = Transaction::withTrashed()
                        ->where('wallet_id', $walletId)
                        ->orWhere('destination_wallet_id', $walletId)
                        ->exists();

                    if ($hasRemainingTx) {
                        Wallet::withTrashed()->where('id', $walletId)->update([
                            'initial_balance' => '0.00',
                            'cached_balance' => '0.00',
                            'revision' => DB::raw('revision + 1'),
                        ]);
                    } else {
                        WalletEntry::query()->where('wallet_id', $walletId)->update(['reversed_entry_id' => null]);
                        WalletEntry::query()->where('wallet_id', $walletId)->delete();
                        $deletedWallets += Wallet::withTrashed()->where('id', $walletId)->forceDelete();
                    }
                }
            }

            // Recalculate cached_balance for any shared wallets touched by deleted private transactions
            foreach ($affectedSharedWalletIds as $sharedWalletId) {
                /** @var Wallet|null $wallet */
                $wallet = Wallet::withTrashed()->find($sharedWalletId);
                if ($wallet !== null) {
                    $credits = WalletEntry::query()
                        ->where('wallet_id', $wallet->id)
                        ->where('direction', 'credit')
                        ->sum('amount');
                    $debits = WalletEntry::query()
                        ->where('wallet_id', $wallet->id)
                        ->where('direction', 'debit')
                        ->sum('amount');

                    $recomputed = bcadd(
                        (string) $wallet->initial_balance,
                        bcsub((string) $credits, (string) $debits, 2),
                        2
                    );
                    $wallet->update([
                        'cached_balance' => $recomputed,
                        'revision' => $wallet->revision + 1,
                    ]);
                }
            }

            SyncOperation::query()
                ->where('family_id', $family->id)
                ->where('user_id', $actor->id)
                ->delete();

            SyncCursor::query()
                ->where('family_id', $family->id)
                ->where('user_id', $actor->id)
                ->delete();

            $deletedCounts = [
                'transactions' => $deletedTransactions,
                'attachments' => $deletedAttachments,
                'recurring_transactions' => $deletedRecurring,
                'wallets' => $deletedWallets,
            ];

            $this->auditLog->record(
                action: 'family.personal_data_reset',
                auditable: $family,
                user: $actor,
                family: $family,
                newValues: ['deleted' => $deletedCounts],
                request: $request
            );

            return [
                'family_id' => $family->id,
                'user_id' => $actor->id,
                'deleted' => $deletedCounts,
            ];
        });

        foreach ($attachmentsToDelete as $attachment) {
            Storage::disk((string) $attachment->disk)->delete((string) $attachment->file_path);
        }

        return $summary;
    }

    private function seedFamilyDefaultCategories(Family $family): void
    {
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
