<?php

declare(strict_types=1);

namespace Tests\Feature;

use App\Enums\CategoryType;
use App\Enums\FamilyRoleSlug;
use App\Enums\LedgerDirection;
use App\Enums\LedgerEntryType;
use App\Enums\TransactionType;
use App\Enums\TransactionVisibility;
use App\Enums\WalletType;
use App\Exceptions\BusinessRuleException;
use App\Models\Category;
use App\Models\Device;
use App\Models\Family;
use App\Models\FamilyMember;
use App\Models\FamilyPermission;
use App\Models\FamilyRole;
use App\Models\Transaction;
use App\Models\User;
use App\Models\Wallet;
use App\Models\WalletEntry;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Route;
use Illuminate\Support\Facades\Schema;
use LogicException;
use Tests\TestCase;

class BackendFoundationTest extends TestCase
{
    use RefreshDatabase;

    public function test_health_endpoint_returns_standardized_api_v1_json_response(): void
    {
        $response = $this->getJson('/api/v1/health');

        $response->assertOk()
            ->assertJsonStructure([
                'success',
                'message',
                'data' => [
                    'service',
                    'api_version',
                    'status',
                    'database_connected',
                    'locale',
                    'timezone',
                    'default_currency',
                ],
                'meta' => [
                    'timestamp',
                ],
            ])
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.api_version', 'v1')
            ->assertJsonPath('data.status', 'healthy')
            ->assertJsonPath('data.database_connected', true)
            ->assertJsonPath('data.locale', 'id')
            ->assertJsonPath('data.timezone', 'Asia/Jakarta')
            ->assertJsonPath('data.default_currency', 'IDR');
    }

    public function test_api_exception_handling_returns_standardized_json_error_structure(): void
    {
        Route::prefix('api/v1')->group(function (): void {
            Route::get('/_test/business-error', function (): void {
                throw new BusinessRuleException(
                    message: 'Saldo rekening tidak mencukupi.',
                    errorCode: 'INSUFFICIENT_WALLET_BALANCE',
                    statusCode: 422,
                    errors: ['wallet_id' => ['Saldo rekening kurang dari nominal pengeluaran.']]
                );
            });
        });

        $notFoundResponse = $this->getJson('/api/v1/non-existent-endpoint');
        $notFoundResponse->assertStatus(404)
            ->assertJsonPath('success', false)
            ->assertJsonPath('error_code', 'NOT_FOUND');

        $businessResponse = $this->getJson('/api/v1/_test/business-error');
        $businessResponse->assertStatus(422)
            ->assertJsonPath('success', false)
            ->assertJsonPath('error_code', 'INSUFFICIENT_WALLET_BALANCE')
            ->assertJsonPath('message', 'Saldo rekening tidak mencukupi.')
            ->assertJsonPath('errors.wallet_id.0', 'Saldo rekening kurang dari nominal pengeluaran.');
    }

    public function test_all_twenty_seven_family_finance_tables_exist_in_database(): void
    {
        $expectedTables = [
            'users',
            'personal_access_tokens',
            'devices',
            'families',
            'family_roles',
            'family_permissions',
            'family_role_permissions',
            'family_members',
            'family_invitations',
            'wallets',
            'categories',
            'transactions',
            'wallet_entries',
            'transaction_attachments',
            'budgets',
            'budget_details',
            'savings_goals',
            'savings_entries',
            'debts',
            'debt_payments',
            'bills',
            'recurring_transactions',
            'notifications',
            'activity_logs',
            'sync_operations',
            'sync_cursors',
            'idempotency_keys',
        ];

        foreach ($expectedTables as $table) {
            $this->assertTrue(
                Schema::hasTable($table),
                "Expected table [{$table}] does not exist in database."
            );
        }
    }

    public function test_seeders_populate_roles_permissions_and_indonesian_default_categories(): void
    {
        $this->seed(DatabaseSeeder::class);

        $this->assertDatabaseCount('family_roles', 4);
        $this->assertGreaterThanOrEqual(25, FamilyPermission::query()->count());

        $ownerRole = FamilyRole::query()->where('slug', FamilyRoleSlug::OWNER->value)->firstOrFail();
        $viewerRole = FamilyRole::query()->where('slug', FamilyRoleSlug::VIEWER->value)->firstOrFail();

        $this->assertTrue($ownerRole->permissions->contains('slug', 'wallet.manage'));
        $this->assertFalse($viewerRole->permissions->contains('slug', 'transaction.create'));
        $this->assertTrue($viewerRole->permissions->contains('slug', 'transaction.view_shared'));

        $incomeCount = Category::query()->where('type', CategoryType::INCOME->value)->where('is_system', true)->count();
        $expenseCount = Category::query()->where('type', CategoryType::EXPENSE->value)->where('is_system', true)->count();

        $this->assertSame(6, $incomeCount);
        $this->assertSame(11, $expenseCount);
        $this->assertDatabaseHas('categories', [
            'name' => 'Makanan & Kebutuhan Dapur',
            'type' => CategoryType::EXPENSE->value,
            'is_system' => true,
        ]);
    }

    public function test_models_relationships_private_visibility_scope_and_immutable_ledger_rules(): void
    {
        $this->seed(DatabaseSeeder::class);

        $ownerUser = User::factory()->create(['name' => 'Budi Santoso']);
        $memberUser = User::factory()->create(['name' => 'Siti Aminah']);

        $device = Device::query()->create([
            'user_id' => $ownerUser->id,
            'device_identifier' => 'pixel-9-pro-001',
            'device_name' => 'Pixel 9 Pro',
            'platform' => 'android',
        ]);
        $this->assertNotEmpty($device->uuid);

        $family = Family::query()->create([
            'name' => 'Keluarga Santoso',
            'currency_code' => 'IDR',
            'timezone' => 'Asia/Jakarta',
            'owner_user_id' => $ownerUser->id,
        ]);

        $ownerRole = FamilyRole::query()->where('slug', FamilyRoleSlug::OWNER->value)->firstOrFail();
        $memberRole = FamilyRole::query()->where('slug', FamilyRoleSlug::MEMBER->value)->firstOrFail();

        $ownerMembership = FamilyMember::query()->create([
            'family_id' => $family->id,
            'user_id' => $ownerUser->id,
            'family_role_id' => $ownerRole->id,
            'role_slug' => FamilyRoleSlug::OWNER->value,
            'status' => 'active',
            'joined_at' => now(),
        ]);

        $memberMembership = FamilyMember::query()->create([
            'family_id' => $family->id,
            'user_id' => $memberUser->id,
            'family_role_id' => $memberRole->id,
            'role_slug' => FamilyRoleSlug::MEMBER->value,
            'status' => 'active',
            'joined_at' => now(),
        ]);

        $this->assertTrue($ownerMembership->hasPermission('wallet.manage'));
        $this->assertTrue($memberMembership->hasPermission('transaction.create'));
        $this->assertFalse($memberMembership->hasPermission('wallet.manage'));

        $wallet = Wallet::query()->create([
            'family_id' => $family->id,
            'created_by_user_id' => $ownerUser->id,
            'name' => 'BCA Keluarga',
            'type' => WalletType::BANK,
            'currency_code' => 'IDR',
            'initial_balance' => '5000000.00',
            'cached_balance' => '5000000.00',
        ]);

        $expenseCategory = Category::query()
            ->where('type', CategoryType::EXPENSE->value)
            ->firstOrFail();

        $sharedTx = Transaction::query()->create([
            'family_id' => $family->id,
            'wallet_id' => $wallet->id,
            'category_id' => $expenseCategory->id,
            'created_by_user_id' => $ownerUser->id,
            'owner_user_id' => $ownerUser->id,
            'type' => TransactionType::EXPENSE,
            'visibility' => TransactionVisibility::SHARED,
            'amount' => '250000.00',
            'transaction_date' => now(),
            'description' => 'Belanja bulanan pasar',
        ]);

        $ownerPrivateTx = Transaction::query()->create([
            'family_id' => $family->id,
            'wallet_id' => $wallet->id,
            'category_id' => $expenseCategory->id,
            'created_by_user_id' => $ownerUser->id,
            'owner_user_id' => $ownerUser->id,
            'type' => TransactionType::EXPENSE,
            'visibility' => TransactionVisibility::PRIVATE,
            'amount' => '100000.00',
            'transaction_date' => now(),
            'description' => 'Kado kejutan pribadi',
        ]);

        // Member should see shared transaction, but NOT owner's private transaction
        $visibleToMember = Transaction::query()
            ->forFamily($family)
            ->visibleToMember($memberMembership)
            ->pluck('id')
            ->all();

        $this->assertContains($sharedTx->id, $visibleToMember);
        $this->assertNotContains($ownerPrivateTx->id, $visibleToMember);

        // Create immutable financial ledger entry (wallet_entries)
        $ledgerEntry = WalletEntry::query()->create([
            'family_id' => $family->id,
            'wallet_id' => $wallet->id,
            'transaction_id' => $sharedTx->id,
            'created_by_user_id' => $ownerUser->id,
            'entry_type' => LedgerEntryType::EXPENSE,
            'direction' => LedgerDirection::DEBIT,
            'amount' => '250000.00',
            'balance_before' => '5000000.00',
            'balance_after' => '4750000.00',
            'occurred_at' => now(),
            'description' => 'Belanja bulanan pasar',
        ]);

        $this->assertSame('250000.00', $ledgerEntry->amount);
        $this->assertSame($wallet->id, $ledgerEntry->wallet->id);

        // Verify immutability: updating a WalletEntry directly must throw LogicException
        $this->expectException(LogicException::class);
        $ledgerEntry->update(['amount' => '300000.00']);
    }
}
