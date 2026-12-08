<?php

declare(strict_types=1);

namespace Tests\Feature\Api\V1;

use App\Enums\FamilyRoleSlug;
use App\Mail\PasswordResetTokenMail;
use App\Models\Category;
use App\Models\Family;
use App\Models\FamilyInvitation;
use App\Models\FamilyMember;
use App\Models\Transaction;
use App\Models\User;
use App\Models\Wallet;
use App\Models\WalletEntry;
use App\Services\AuthService;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Mail;
use Tests\TestCase;

class AuthAndFamilyManagementTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    public function test_user_can_register_with_initial_family_login_update_profile_and_logout(): void
    {
        $registerResponse = $this->postJson('/api/v1/auth/register', [
            'name' => 'Aryo Pratama',
            'email' => 'aryo@example.com',
            'phone' => '081234567890',
            'password' => 'SecretPass123!',
            'password_confirmation' => 'SecretPass123!',
            'family_name' => 'Keluarga Aryo',
            'currency_code' => 'IDR',
            'device_identifier' => 'pixel-9-aryo',
            'device_name' => 'Google Pixel 9',
            'platform' => 'android',
        ]);

        $registerResponse->assertCreated()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.user.email', 'aryo@example.com')
            ->assertJsonPath('data.user.default_family.name', 'Keluarga Aryo')
            ->assertJsonPath('data.device.device_identifier', 'pixel-9-aryo');

        $token = (string) $registerResponse->json('data.access_token');
        $this->assertNotEmpty($token);

        $familyId = (int) $registerResponse->json('data.user.default_family_id');
        $this->assertGreaterThan(0, $familyId);

        // Verify default categories were seeded specifically for the newly created family
        $familyCategoryCount = Category::query()->where('family_id', $familyId)->count();
        $this->assertSame(17, $familyCategoryCount);

        // Fetch profile (/auth/me)
        $meResponse = $this->withHeader('Authorization', 'Bearer '.$token)
            ->getJson('/api/v1/auth/me');

        $meResponse->assertOk()
            ->assertJsonPath('data.email', 'aryo@example.com')
            ->assertJsonPath('data.memberships.0.role_slug', FamilyRoleSlug::OWNER->value);

        // Update profile
        $profileResponse = $this->withHeader('Authorization', 'Bearer '.$token)
            ->putJson('/api/v1/auth/profile', [
                'name' => 'Aryo Pratama Wijaya',
                'phone' => '081111222333',
            ]);

        $profileResponse->assertOk()
            ->assertJsonPath('data.name', 'Aryo Pratama Wijaya')
            ->assertJsonPath('data.phone', '081111222333');

        // Logout current device
        $logoutResponse = $this->withHeader('Authorization', 'Bearer '.$token)
            ->postJson('/api/v1/auth/logout');
        $logoutResponse->assertOk();

        $this->assertDatabaseCount('personal_access_tokens', 0);

        // Login again
        $loginResponse = $this->postJson('/api/v1/auth/login', [
            'email' => 'aryo@example.com',
            'password' => 'SecretPass123!',
            'device_identifier' => 'pixel-9-aryo',
            'device_name' => 'Google Pixel 9',
            'platform' => 'android',
        ]);

        $loginResponse->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.user.name', 'Aryo Pratama Wijaya');

        // Wrong password returns 401
        $invalidLogin = $this->postJson('/api/v1/auth/login', [
            'email' => 'aryo@example.com',
            'password' => 'WrongPassword!',
        ]);
        $invalidLogin->assertStatus(401)
            ->assertJsonPath('error_code', 'INVALID_CREDENTIALS');
    }

    public function test_password_reset_flow_verifies_token_updates_password_and_revokes_tokens(): void
    {
        Mail::fake();

        $user = User::factory()->create([
            'email' => 'resetme@example.com',
            'password' => 'OldPassword123!',
        ]);
        $user->createToken('test-device');
        $this->assertDatabaseCount('personal_access_tokens', 1);

        $forgotResponse = $this->postJson('/api/v1/auth/forgot-password', [
            'email' => 'resetme@example.com',
        ]);
        $forgotResponse->assertOk();

        $capturedToken = null;
        Mail::assertSent(PasswordResetTokenMail::class, function (PasswordResetTokenMail $mail) use (&$capturedToken): bool {
            $capturedToken = $mail->token;

            return $mail->hasTo('resetme@example.com') && strlen($mail->token) === 8;
        });

        $this->assertNotNull($capturedToken);

        $resetResponse = $this->postJson('/api/v1/auth/reset-password', [
            'email' => 'resetme@example.com',
            'token' => $capturedToken,
            'password' => 'NewPassword456!',
            'password_confirmation' => 'NewPassword456!',
        ]);

        $resetResponse->assertOk()
            ->assertJsonPath('success', true);

        // Existing Sanctum tokens must be revoked after password reset
        $this->assertDatabaseCount('personal_access_tokens', 0);

        // User can now log in with the new password
        $loginResponse = $this->postJson('/api/v1/auth/login', [
            'email' => 'resetme@example.com',
            'password' => 'NewPassword456!',
        ]);
        $loginResponse->assertOk();
    }

    public function test_family_creation_switching_invitation_acceptance_and_member_role_management(): void
    {
        $owner = User::factory()->create(['email' => 'owner@family.id']);
        $invitee = User::factory()->create(['email' => 'wife@family.id']);

        // 1. Owner creates Family 1 and Family 2
        $createFam1 = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Utama',
            'currency_code' => 'IDR',
            'timezone' => 'Asia/Jakarta',
        ]);
        $createFam1->assertCreated();
        $family1Id = (int) $createFam1->json('data.id');

        $createFam2 = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Besar Orang Tua',
            'currency_code' => 'IDR',
            'timezone' => 'Asia/Jakarta',
        ]);
        $createFam2->assertCreated();
        $family2Id = (int) $createFam2->json('data.id');

        // 2. Owner switches active default family to Family 2
        $switchResponse = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/families/{$family2Id}/switch");
        $switchResponse->assertOk()
            ->assertJsonPath('data.default_family_id', $family2Id);

        $this->assertSame($family2Id, $owner->fresh()->default_family_id);

        // 3. Owner creates an invitation for invitee to join Family 1 as 'member'
        $inviteResponse = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/families/{$family1Id}/invitations", [
                'email' => 'wife@family.id',
                'role' => FamilyRoleSlug::MEMBER->value,
                'expires_in_hours' => 48,
            ]);

        $inviteResponse->assertCreated()
            ->assertJsonPath('data.status', 'pending')
            ->assertJsonPath('data.role.slug', FamilyRoleSlug::MEMBER->value);

        $invitationCode = (string) $inviteResponse->json('data.invitation_code');
        $this->assertStringStartsWith('FF-', $invitationCode);

        // Ensure plaintext invitation code is NOT stored in database
        $this->assertDatabaseMissing('family_invitations', [
            'invitation_code_hash' => $invitationCode,
        ]);

        // 4. Another user with wrong email cannot accept an email-bound invitation
        $stranger = User::factory()->create(['email' => 'stranger@other.id']);
        $wrongAccept = $this->actingAs($stranger, 'sanctum')
            ->postJson('/api/v1/invitations/accept', [
                'invitation_code' => $invitationCode,
            ]);
        $wrongAccept->assertStatus(403)
            ->assertJsonPath('error_code', 'INVITATION_EMAIL_MISMATCH');

        // 5. Invitee accepts the invitation
        $acceptResponse = $this->actingAs($invitee, 'sanctum')
            ->postJson('/api/v1/invitations/accept', [
                'invitation_code' => $invitationCode,
            ]);

        $acceptResponse->assertOk()
            ->assertJsonPath('data.family_id', $family1Id)
            ->assertJsonPath('data.role_slug', FamilyRoleSlug::MEMBER->value);

        $inviteeMemberId = (int) $acceptResponse->json('data.id');

        // 6. Owner promotes invitee to 'admin' and grants custom permission override
        $updateMemberResponse = $this->actingAs($owner, 'sanctum')
            ->putJson("/api/v1/families/{$family1Id}/members/{$inviteeMemberId}", [
                'role' => FamilyRoleSlug::ADMIN->value,
                'custom_permissions' => [
                    'transaction.view_private' => true,
                ],
            ]);

        $updateMemberResponse->assertOk()
            ->assertJsonPath('data.role_slug', FamilyRoleSlug::ADMIN->value);

        $this->assertSame(
            ['transaction.view_private' => true],
            $updateMemberResponse->json('data.custom_permissions')
        );

        $effectivePermissions = $updateMemberResponse->json('data.effective_permissions');
        $this->assertContains('transaction.view_private', $effectivePermissions);

        // 7. Owner cannot be removed from their own family
        $ownerMemberId = FamilyMember::query()
            ->where('family_id', $family1Id)
            ->where('user_id', $owner->id)
            ->value('id');

        $removeOwnerAttempt = $this->actingAs($owner, 'sanctum')
            ->deleteJson("/api/v1/families/{$family1Id}/members/{$ownerMemberId}");
        $removeOwnerAttempt->assertStatus(422)
            ->assertJsonPath('error_code', 'CANNOT_REMOVE_FAMILY_OWNER');

        // 8. Owner removes the member
        $removeMemberResponse = $this->actingAs($owner, 'sanctum')
            ->deleteJson("/api/v1/families/{$family1Id}/members/{$inviteeMemberId}");
        $removeMemberResponse->assertOk();

        // Removed member can no longer access Family 1
        $removedAccessAttempt = $this->actingAs($invitee, 'sanctum')
            ->getJson("/api/v1/families/{$family1Id}");
        $removedAccessAttempt->assertStatus(403);
    }

    public function test_expired_invitation_is_rejected_with_clear_business_error(): void
    {
        $owner = User::factory()->create();
        $invitee = User::factory()->create();

        $createFam = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Test Kedaluwarsa',
        ]);
        $familyId = (int) $createFam->json('data.id');

        $inviteResponse = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/families/{$familyId}/invitations", [
                'role' => FamilyRoleSlug::VIEWER->value,
            ]);
        $code = (string) $inviteResponse->json('data.invitation_code');

        // Force expire in DB
        FamilyInvitation::query()->update(['expires_at' => now()->subMinute()]);

        $acceptResponse = $this->actingAs($invitee, 'sanctum')
            ->postJson('/api/v1/invitations/accept', [
                'invitation_code' => $code,
            ]);

        $acceptResponse->assertStatus(422)
            ->assertJsonPath('error_code', 'INVITATION_EXPIRED');
    }

    public function test_strict_family_data_isolation_prevents_cross_family_and_unauthorized_role_access(): void
    {
        $userA = User::factory()->create(['name' => 'Kepala Keluarga A']);
        $userB = User::factory()->create(['name' => 'Kepala Keluarga B']);
        $viewerA = User::factory()->create(['name' => 'Pengamat Keluarga A']);

        // User A creates Family A
        $famAResponse = $this->actingAs($userA, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga A',
        ]);
        $familyAId = (int) $famAResponse->json('data.id');

        // User B creates Family B
        $famBResponse = $this->actingAs($userB, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga B',
        ]);
        $familyBId = (int) $famBResponse->json('data.id');

        // Add viewerA to Family A with 'viewer' role
        $inviteViewer = $this->actingAs($userA, 'sanctum')
            ->postJson("/api/v1/families/{$familyAId}/invitations", [
                'role' => FamilyRoleSlug::VIEWER->value,
            ]);
        $this->actingAs($viewerA, 'sanctum')->postJson('/api/v1/invitations/accept', [
            'invitation_code' => $inviteViewer->json('data.invitation_code'),
        ]);

        // 1. User A CANNOT view, update, list members, invite, or switch to Family B
        $this->actingAs($userA, 'sanctum')
            ->getJson("/api/v1/families/{$familyBId}")
            ->assertStatus(403);

        $this->actingAs($userA, 'sanctum')
            ->putJson("/api/v1/families/{$familyBId}", ['name' => 'Bajakan'])
            ->assertStatus(403);

        $this->actingAs($userA, 'sanctum')
            ->getJson("/api/v1/families/{$familyBId}/members")
            ->assertStatus(403);

        $this->actingAs($userA, 'sanctum')
            ->postJson("/api/v1/families/{$familyBId}/invitations", ['role' => 'member'])
            ->assertStatus(403);

        $this->actingAs($userA, 'sanctum')
            ->postJson("/api/v1/families/{$familyBId}/switch")
            ->assertStatus(403);

        // 2. Viewer in Family A CAN view Family A and its members, but CANNOT update family settings or invite members
        $this->actingAs($viewerA, 'sanctum')
            ->getJson("/api/v1/families/{$familyAId}")
            ->assertOk();

        $this->actingAs($viewerA, 'sanctum')
            ->getJson("/api/v1/families/{$familyAId}/members")
            ->assertOk();

        $this->actingAs($viewerA, 'sanctum')
            ->putJson("/api/v1/families/{$familyAId}", ['name' => 'Ubah oleh Viewer'])
            ->assertStatus(403);

        $this->actingAs($viewerA, 'sanctum')
            ->postJson("/api/v1/families/{$familyAId}/invitations", ['role' => 'member'])
            ->assertStatus(403);
    }

    public function test_owner_can_reset_family_data_and_member_can_reset_personal_data(): void
    {
        $owner = User::factory()->create(['password' => bcrypt('OwnerPass123!')]);
        $member = User::factory()->create(['password' => bcrypt('MemberPass123!')]);

        /** @var AuthService $authService */
        $authService = app(AuthService::class);
        $ownerResult = $authService->register([
            'name' => 'Owner Keluarga',
            'email' => 'owner-reset@example.com',
            'password' => 'OwnerPass123!',
            'family_name' => 'Keluarga Reset',
            'currency_code' => 'IDR',
        ]);
        $owner = $ownerResult['user'];
        $familyId = (int) $owner->default_family_id;

        $inviteRes = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/families/{$familyId}/invitations", ['role' => 'member']);
        $inviteRes->assertCreated();

        $this->actingAs($member, 'sanctum')
            ->postJson('/api/v1/invitations/accept', [
                'invitation_code' => $inviteRes->json('data.invitation_code'),
            ])
            ->assertOk();

        $category = Category::query()
            ->where('family_id', $familyId)
            ->where('type', 'expense')
            ->firstOrFail();

        // Owner creates a shared wallet & shared transaction
        $sharedWalletRes = $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/wallets', [
                'name' => 'Kas Keluarga',
                'type' => 'cash',
                'visibility' => 'shared',
                'initial_balance' => 1000000,
            ]);
        $sharedWalletRes->assertCreated();
        $sharedWalletId = (int) $sharedWalletRes->json('data.id');

        $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/transactions', [
                'wallet_id' => $sharedWalletId,
                'category_id' => $category->id,
                'type' => 'expense',
                'visibility' => 'shared',
                'amount' => 100000,
                'transaction_date' => now()->toDateTimeString(),
                'description' => 'Belanja Keluarga',
            ])
            ->assertCreated();

        // Member creates a private transaction on the shared wallet (members cannot create wallets by default)
        $this->actingAs($member, 'sanctum')
            ->postJson('/api/v1/transactions', [
                'wallet_id' => $sharedWalletId,
                'category_id' => $category->id,
                'type' => 'expense',
                'visibility' => 'private',
                'amount' => 50000,
                'transaction_date' => now()->toDateTimeString(),
                'description' => 'Jajan Pribadi',
            ])
            ->assertCreated();

        // Owner also creates a private wallet to verify private wallet deletion on owner's personal reset
        $ownerPrivateWalletRes = $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/wallets', [
                'name' => 'Dompet Pribadi Owner',
                'type' => 'cash',
                'visibility' => 'private',
                'initial_balance' => 500000,
            ]);
        $ownerPrivateWalletRes->assertCreated();
        $ownerPrivateWalletId = (int) $ownerPrivateWalletRes->json('data.id');

        // Member CANNOT reset entire family
        $this->actingAs($member, 'sanctum')
            ->postJson("/api/v1/families/{$familyId}/reset", [
                'mode' => 'transactions_only',
                'password' => 'MemberPass123!',
                'confirmation' => 'RESET',
            ])
            ->assertStatus(403);

        // Wrong password returns 422
        $this->actingAs($member, 'sanctum')
            ->postJson("/api/v1/families/{$familyId}/reset-personal", [
                'password' => 'SalahPassword',
                'confirmation' => 'RESET',
            ])
            ->assertStatus(422);

        // Member resets personal data -> private tx removed & shared wallet balance recalculated, shared tx & owner private wallet intact
        $this->actingAs($member, 'sanctum')
            ->postJson("/api/v1/families/{$familyId}/reset-personal", [
                'password' => 'MemberPass123!',
                'confirmation' => 'RESET',
            ])
            ->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.deleted.transactions', 1);

        $this->assertSame(0, Transaction::query()->where('family_id', $familyId)->where('visibility', 'private')->count());
        $this->assertSame(1, Transaction::query()->where('family_id', $familyId)->where('visibility', 'shared')->count());
        $this->assertDatabaseHas('wallets', [
            'id' => $sharedWalletId,
            'cached_balance' => '900000.00',
        ]);
        $this->assertDatabaseHas('wallets', ['id' => $ownerPrivateWalletId]);

        // Owner resets personal data -> owner private wallet removed, shared data intact
        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/families/{$familyId}/reset-personal", [
                'password' => 'OwnerPass123!',
                'confirmation' => 'RESET',
            ])
            ->assertOk()
            ->assertJsonPath('data.deleted.wallets', 1);

        $this->assertDatabaseMissing('wallets', ['id' => $ownerPrivateWalletId]);
        $this->assertDatabaseHas('wallets', ['id' => $sharedWalletId]);

        // Owner resets family transactions_only -> shared tx deleted, shared wallet kept with 0.00 balance
        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/families/{$familyId}/reset", [
                'mode' => 'transactions_only',
                'password' => 'OwnerPass123!',
                'confirmation' => 'RESET',
            ])
            ->assertOk()
            ->assertJsonPath('data.mode', 'transactions_only');

        $this->assertSame(0, Transaction::query()->where('family_id', $familyId)->count());
        $this->assertSame(0, WalletEntry::query()->where('family_id', $familyId)->count());
        $this->assertDatabaseHas('wallets', [
            'id' => $sharedWalletId,
            'initial_balance' => '0.00',
            'cached_balance' => '0.00',
        ]);

        // Owner resets family full -> wallets deleted & 17 default categories restored
        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/families/{$familyId}/reset", [
                'mode' => 'full',
                'password' => 'OwnerPass123!',
                'confirmation' => 'RESET',
            ])
            ->assertOk()
            ->assertJsonPath('data.mode', 'full');

        $this->assertSame(0, Wallet::query()->where('family_id', $familyId)->count());
        $this->assertSame(17, Category::query()->where('family_id', $familyId)->count());
    }
}
