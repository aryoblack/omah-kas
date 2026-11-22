<?php

declare(strict_types=1);

namespace Tests\Feature\Api\V1;

use App\Enums\FamilyRoleSlug;
use App\Enums\LedgerDirection;
use App\Enums\LedgerEntryType;
use App\Models\User;
use App\Models\Wallet;
use App\Services\LedgerService;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class WalletAndCategoryTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    public function test_wallet_crud_initial_balance_ledger_integration_and_direct_balance_mutation_protection(): void
    {
        $owner = User::factory()->create(['name' => 'Kepala Keluarga']);

        $famResponse = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Harmonis',
            'currency_code' => 'IDR',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResponse->json('data.id');

        // 1. Create a wallet with initial_balance = 2500000.00
        $createResponse = $this->actingAs($owner, 'sanctum')
            ->withHeader('X-Family-ID', (string) $familyId)
            ->postJson('/api/v1/wallets', [
                'name' => 'Rekening BCA Utama',
                'type' => 'bank',
                'visibility' => 'shared',
                'account_number' => '1234567890',
                'institution_name' => 'Bank Central Asia',
                'initial_balance' => '2500000.00',
                'color' => '#16A34A',
                'icon' => 'account_balance',
            ]);

        $createResponse->assertCreated()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.name', 'Rekening BCA Utama')
            ->assertJsonPath('data.type', 'bank')
            ->assertJsonPath('data.visibility', 'shared')
            ->assertJsonPath('data.initial_balance', '2500000.00')
            ->assertJsonPath('data.cached_balance', '2500000.00')
            ->assertJsonPath('data.balance', '2500000.00');

        $walletId = (int) $createResponse->json('data.id');
        $walletUuid = (string) $createResponse->json('data.uuid');

        // 2. Check /wallets/{id}/balance formula: Saldo = Initial Balance + Total Credit - Total Debit
        $balanceResponse = $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/wallets/{$walletUuid}/balance");

        $balanceResponse->assertOk()
            ->assertJsonPath('data.initial_balance', '2500000.00')
            ->assertJsonPath('data.total_credit', '0.00')
            ->assertJsonPath('data.total_debit', '0.00')
            ->assertJsonPath('data.calculated_balance', '2500000.00')
            ->assertJsonPath('data.cached_balance', '2500000.00')
            ->assertJsonPath('data.is_reconciled', true);

        // 3. Record 1 credit entry and 1 debit entry via LedgerService and verify balance & /entries endpoint
        $wallet = Wallet::query()->findOrFail($walletId);
        $ledger = app(LedgerService::class);

        $ledger->recordEntry(
            wallet: $wallet,
            actor: $owner,
            entryType: LedgerEntryType::INCOME,
            direction: LedgerDirection::CREDIT,
            amount: '1000000.00',
            description: 'Gaji tambahan'
        );

        $ledger->recordEntry(
            wallet: $wallet,
            actor: $owner,
            entryType: LedgerEntryType::EXPENSE,
            direction: LedgerDirection::DEBIT,
            amount: '350000.00',
            description: 'Bayar listrik'
        );

        // Expected balance: 2,500,000 + 1,000,000 - 350,000 = 3,150,000.00
        $afterEntriesBalance = $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/wallets/{$walletId}/balance");

        $afterEntriesBalance->assertOk()
            ->assertJsonPath('data.initial_balance', '2500000.00')
            ->assertJsonPath('data.total_credit', '1000000.00')
            ->assertJsonPath('data.total_debit', '350000.00')
            ->assertJsonPath('data.calculated_balance', '3150000.00')
            ->assertJsonPath('data.cached_balance', '3150000.00')
            ->assertJsonPath('data.is_reconciled', true)
            ->assertJsonPath('data.entries_count', 2);

        $entriesResponse = $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/wallets/{$walletId}/entries?per_page=10");

        $entriesResponse->assertOk()
            ->assertJsonCount(2, 'data')
            ->assertJsonPath('meta.total', 2);

        // 4. Attempting to modify cached_balance or initial_balance directly via PUT /wallets/{id} must be rejected
        $directMutationAttempt = $this->actingAs($owner, 'sanctum')
            ->putJson("/api/v1/wallets/{$walletId}", [
                'name' => 'BCA Hacked',
                'cached_balance' => '99999999.00',
            ]);

        $directMutationAttempt->assertStatus(422)
            ->assertJsonPath('error_code', 'DIRECT_BALANCE_MUTATION_FORBIDDEN');

        $initialMutationAttempt = $this->actingAs($owner, 'sanctum')
            ->putJson("/api/v1/wallets/{$walletId}", [
                'initial_balance' => '5000000.00',
            ]);

        $initialMutationAttempt->assertStatus(422)
            ->assertJsonPath('error_code', 'INITIAL_BALANCE_IMMUTABLE');

        // 5. Updating wallet metadata (name, institution, is_archived) succeeds without corrupting balance
        $updateMetaResponse = $this->actingAs($owner, 'sanctum')
            ->putJson("/api/v1/wallets/{$walletId}", [
                'name' => 'Rekening BCA Operasional',
                'is_archived' => false,
            ]);

        $updateMetaResponse->assertOk()
            ->assertJsonPath('data.name', 'Rekening BCA Operasional')
            ->assertJsonPath('data.cached_balance', '3150000.00');

        // 6. Deleting a wallet that already has ledger history is rejected; empty wallet can be deleted
        $deleteWithHistory = $this->actingAs($owner, 'sanctum')
            ->deleteJson("/api/v1/wallets/{$walletId}");
        $deleteWithHistory->assertStatus(422)
            ->assertJsonPath('error_code', 'WALLET_HAS_LEDGER_HISTORY');

        $emptyWalletResp = $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/wallets', [
                'name' => 'Dompet Sementara',
                'type' => 'cash',
                'initial_balance' => '0.00',
            ]);
        $emptyWalletId = (int) $emptyWalletResp->json('data.id');

        $this->actingAs($owner, 'sanctum')
            ->deleteJson("/api/v1/wallets/{$emptyWalletId}")
            ->assertOk();
    }

    public function test_wallet_visibility_and_family_isolation_rules(): void
    {
        $owner = User::factory()->create(['email' => 'owner@fam1.id']);
        $admin = User::factory()->create(['email' => 'admin@fam1.id']);
        $member = User::factory()->create(['email' => 'member@fam1.id']);
        $otherFamilyOwner = User::factory()->create(['email' => 'owner@fam2.id']);

        $fam1Resp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga 1',
            'set_as_default' => true,
        ]);
        $family1Id = (int) $fam1Resp->json('data.id');

        $fam2Resp = $this->actingAs($otherFamilyOwner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga 2',
            'set_as_default' => true,
        ]);
        $family2Id = (int) $fam2Resp->json('data.id');

        // Invite admin and member to Family 1
        $invAdmin = $this->actingAs($owner, 'sanctum')->postJson("/api/v1/families/{$family1Id}/invitations", [
            'role' => FamilyRoleSlug::ADMIN->value,
        ]);
        $this->actingAs($admin, 'sanctum')->postJson('/api/v1/invitations/accept', [
            'invitation_code' => $invAdmin->json('data.invitation_code'),
        ]);

        $invMember = $this->actingAs($owner, 'sanctum')->postJson("/api/v1/families/{$family1Id}/invitations", [
            'role' => FamilyRoleSlug::MEMBER->value,
        ]);
        $this->actingAs($member, 'sanctum')->postJson('/api/v1/invitations/accept', [
            'invitation_code' => $invMember->json('data.invitation_code'),
        ]);

        // Owner creates 1 shared wallet and 1 private wallet
        $sharedWalletResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Kas Rumah Tangga Bersama',
            'type' => 'cash',
            'visibility' => 'shared',
            'initial_balance' => '1000000.00',
        ]);
        $sharedWalletId = (int) $sharedWalletResp->json('data.id');

        $privateWalletResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Tabungan Pribadi Ayah',
            'type' => 'savings',
            'visibility' => 'private',
            'initial_balance' => '10000000.00',
        ]);
        $privateWalletId = (int) $privateWalletResp->json('data.id');

        // 1. Member and Admin (without transaction.view_private) only see the shared wallet in GET /wallets
        $memberList = $this->actingAs($member, 'sanctum')->getJson('/api/v1/wallets');
        $memberList->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.id', $sharedWalletId);

        // 2. Member and Admin are forbidden (403) from viewing Owner's private wallet balance or details
        $this->actingAs($member, 'sanctum')
            ->getJson("/api/v1/wallets/{$privateWalletId}/balance")
            ->assertStatus(403);

        $this->actingAs($admin, 'sanctum')
            ->getJson("/api/v1/wallets/{$privateWalletId}")
            ->assertStatus(403);

        // 3. Member (without wallet.manage) cannot create or update wallets
        $this->actingAs($member, 'sanctum')
            ->postJson('/api/v1/wallets', [
                'name' => 'Dompet Baru Member',
                'type' => 'cash',
            ])
            ->assertStatus(403);

        // 4. Other family owner cannot access Family 1 wallets even if passing walletId or X-Family-ID
        $this->actingAs($otherFamilyOwner, 'sanctum')
            ->getJson("/api/v1/wallets/{$sharedWalletId}")
            ->assertStatus(404);

        $this->actingAs($otherFamilyOwner, 'sanctum')
            ->withHeader('X-Family-ID', (string) $family1Id)
            ->getJson('/api/v1/wallets')
            ->assertStatus(403);
    }

    public function test_income_and_expense_categories_crud_pagination_and_system_category_protection(): void
    {
        $owner = User::factory()->create();

        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Kategori',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        // 1. List income categories (6 default system categories)
        $incomeList = $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/categories?type=income&per_page=10');

        $incomeList->assertOk()
            ->assertJsonCount(6, 'data')
            ->assertJsonPath('meta.total', 6);

        // 2. List expense categories with pagination (11 default system categories)
        $expenseList = $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/categories?type=expense&per_page=5');

        $expenseList->assertOk()
            ->assertJsonCount(5, 'data')
            ->assertJsonPath('meta.total', 11)
            ->assertJsonPath('meta.last_page', 3);

        $systemCategoryId = (int) $incomeList->json('data.0.id');

        // 3. System categories cannot be deleted or have their type changed
        $this->actingAs($owner, 'sanctum')
            ->deleteJson("/api/v1/categories/{$systemCategoryId}")
            ->assertStatus(422)
            ->assertJsonPath('error_code', 'CANNOT_DELETE_SYSTEM_CATEGORY');

        $this->actingAs($owner, 'sanctum')
            ->putJson("/api/v1/categories/{$systemCategoryId}", [
                'type' => 'expense',
            ])
            ->assertStatus(422)
            ->assertJsonPath('error_code', 'SYSTEM_CATEGORY_TYPE_IMMUTABLE');

        // 4. Create custom income and expense categories
        $customIncome = $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/categories', [
                'name' => 'Royalti Buku & Kursus',
                'type' => 'income',
                'icon' => 'menu_book',
                'color' => '#16A34A',
            ]);

        $customIncome->assertCreated()
            ->assertJsonPath('data.name', 'Royalti Buku & Kursus')
            ->assertJsonPath('data.type', 'income')
            ->assertJsonPath('data.is_system', false);

        $customCatId = (int) $customIncome->json('data.id');

        // Duplicate name in same family & type is rejected
        $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/categories', [
                'name' => 'royalti buku & kursus',
                'type' => 'income',
            ])
            ->assertStatus(422)
            ->assertJsonPath('error_code', 'DUPLICATE_CATEGORY_NAME');

        // 5. Update custom category
        $this->actingAs($owner, 'sanctum')
            ->putJson("/api/v1/categories/{$customCatId}", [
                'name' => 'Royalti Digital',
                'color' => '#0D9488',
            ])
            ->assertOk()
            ->assertJsonPath('data.name', 'Royalti Digital')
            ->assertJsonPath('data.revision', 2);

        // 6. Delete unused custom category
        $this->actingAs($owner, 'sanctum')
            ->deleteJson("/api/v1/categories/{$customCatId}")
            ->assertOk();
    }
}
