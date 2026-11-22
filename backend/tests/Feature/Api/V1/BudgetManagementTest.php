<?php

declare(strict_types=1);

namespace Tests\Feature\Api\V1;

use App\Enums\CategoryType;
use App\Enums\FamilyRoleSlug;
use App\Models\Category;
use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class BudgetManagementTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    public function test_monthly_budget_creation_actual_expense_aggregation_alert_thresholds_and_transfer_exclusion(): void
    {
        $owner = User::factory()->create(['name' => 'Ayah']);
        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Anggaran',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        $wallet1 = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'BCA Utama',
            'type' => 'bank',
            'initial_balance' => '15000000.00',
        ])->json('data');

        $wallet2 = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Dompet Belanja',
            'type' => 'cash',
            'initial_balance' => '2000000.00',
        ])->json('data');

        $incomeCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::INCOME->value)
            ->firstOrFail();

        $foodCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->where('name', 'Makanan & Kebutuhan Dapur')
            ->firstOrFail();

        $transportCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->where('name', 'Transportasi & BBM')
            ->firstOrFail();

        $entertainmentCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->where('name', 'Hiburan & Rekreasi')
            ->firstOrFail();

        $unbudgetedHealthCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->where('name', 'Kesehatan & Medis')
            ->firstOrFail();

        // 1. Attempting to allocate a budget detail to an INCOME category must be rejected (422)
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/budgets', [
            'period_year' => 2026,
            'period_month' => 11,
            'total_amount' => '5000000.00',
            'details' => [
                [
                    'category_id' => $incomeCat->id,
                    'amount' => '1000000.00',
                ],
            ],
        ])->assertStatus(422)
            ->assertJsonPath('error_code', 'BUDGET_REQUIRES_EXPENSE_CATEGORY');

        // 2. Attempting to create budget details whose sum exceeds total_amount must be rejected (422)
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/budgets', [
            'period_year' => 2026,
            'period_month' => 11,
            'total_amount' => '2000000.00',
            'details' => [
                ['category_id' => $foodCat->id, 'amount' => '1500000.00'],
                ['category_id' => $transportCat->id, 'amount' => '1000000.00'],
            ],
        ])->assertStatus(422)
            ->assertJsonPath('error_code', 'BUDGET_DETAILS_EXCEED_TOTAL');

        // 3. Create valid November 2026 Budget:
        // Total Budget: 5,000,000.00
        // - Food: 2,000,000.00 (alert_threshold: 80%)
        // - Transport: 1,000,000.00 (alert_threshold: 75%)
        // - Entertainment: 500,000.00 (alert_threshold: 80%)
        // (Allocated = 3,500,000.00 | Unallocated = 1,500,000.00)
        $createBudgetResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/budgets', [
            'name' => 'Anggaran Keluarga November 2026',
            'period_year' => 2026,
            'period_month' => 11,
            'total_amount' => '5000000.00',
            'notes' => 'Disiplin hemat akhir tahun',
            'details' => [
                [
                    'category_id' => $foodCat->id,
                    'amount' => '2000000.00',
                    'alert_threshold_percent' => 80,
                ],
                [
                    'category_id' => $transportCat->id,
                    'amount' => '1000000.00',
                    'alert_threshold_percent' => 75,
                ],
                [
                    'category_id' => $entertainmentCat->id,
                    'amount' => '500000.00',
                    'alert_threshold_percent' => 80,
                ],
            ],
        ]);

        $createBudgetResp->assertCreated()
            ->assertJsonPath('data.total_amount', '5000000.00')
            ->assertJsonCount(3, 'data.details');

        $budgetId = (int) $createBudgetResp->json('data.id');

        // Duplicate budget period in the same family must be rejected (422)
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/budgets', [
            'period_year' => 2026,
            'period_month' => 11,
            'total_amount' => '4000000.00',
        ])->assertStatus(422)
            ->assertJsonPath('error_code', 'DUPLICATE_BUDGET_PERIOD');

        // 4. Record transactions in November 2026:
        // - Food Expense: 1,700,000.00 (85% of 2,000,000 -> triggers 'warning' since threshold is 80%)
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'wallet_id' => $wallet1['id'],
            'category_id' => $foodCat->id,
            'amount' => '1700000.00',
            'transaction_date' => '2026-11-10 10:00:00',
            'description' => 'Belanja Dapur Bulanan',
        ])->assertCreated();

        // - Transport Expense: 300,000.00 (30% of 1,000,000 -> 'normal')
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'wallet_id' => $wallet2['id'],
            'category_id' => $transportCat->id,
            'amount' => '300000.00',
            'transaction_date' => '2026-11-12 08:00:00',
            'description' => 'Isi BBM',
        ])->assertCreated();

        // - Entertainment Expense: 600,000.00 (120% of 500,000 -> triggers 'exceeded' / over budget!)
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'wallet_id' => $wallet1['id'],
            'category_id' => $entertainmentCat->id,
            'amount' => '600000.00',
            'transaction_date' => '2026-11-15 19:00:00',
            'description' => 'Rekreasi Akhir Pekan',
        ])->assertCreated();

        // - Unbudgeted Health Expense: 400,000.00
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'wallet_id' => $wallet1['id'],
            'category_id' => $unbudgetedHealthCat->id,
            'amount' => '400000.00',
            'transaction_date' => '2026-11-18 11:00:00',
            'description' => 'Vitamin & Obat',
        ])->assertCreated();

        // - Deleted Expense: 900,000.00 (soft-deleted -> MUST NOT be counted!)
        $deletedTx = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'wallet_id' => $wallet1['id'],
            'category_id' => $transportCat->id,
            'amount' => '900000.00',
            'transaction_date' => '2026-11-19 10:00:00',
            'description' => 'Salah Input Transport',
        ])->json('data');
        $this->actingAs($owner, 'sanctum')->deleteJson("/api/v1/transactions/{$deletedTx['uuid']}")->assertOk();

        // - Internal Wallet Transfer: 3,000,000.00 (MUST NOT be counted as expense!)
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions/transfer', [
            'wallet_id' => $wallet1['id'],
            'destination_wallet_id' => $wallet2['id'],
            'amount' => '3000000.00',
            'transaction_date' => '2026-11-20 09:00:00',
            'description' => 'Pindah Dana ke Dompet Belanja',
        ])->assertCreated();

        // - Income Transaction: 10,000,000.00 (MUST NOT affect expense budget!)
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'income',
            'wallet_id' => $wallet1['id'],
            'category_id' => $incomeCat->id,
            'amount' => '10000000.00',
            'transaction_date' => '2026-11-21 09:00:00',
            'description' => 'Gaji Masuk',
        ])->assertCreated();

        // 5. Verify GET /api/v1/budgets/{id}/progress
        // Expected:
        // - budgeted_categories_spent: 1,700,000 + 300,000 + 600,000 = 2,600,000.00
        // - unbudgeted_categories_spent: 400,000.00
        // - total_actual_spent: 3,000,000.00
        // - total_remaining_amount: 5,000,000 - 3,000,000 = 2,000,000.00
        // - overall_utilization_percent: 60.00%
        $progressResp = $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/budgets/{$budgetId}/progress");

        $progressResp->assertOk()
            ->assertJsonPath('data.total_budgeted_amount', '5000000.00')
            ->assertJsonPath('data.allocated_categories_amount', '3500000.00')
            ->assertJsonPath('data.unallocated_budget_amount', '1500000.00')
            ->assertJsonPath('data.budgeted_categories_spent', '2600000.00')
            ->assertJsonPath('data.unbudgeted_categories_spent', '400000.00')
            ->assertJsonPath('data.total_actual_spent', '3000000.00')
            ->assertJsonPath('data.total_remaining_amount', '2000000.00')
            ->assertJsonPath('data.overall_utilization_percent', '60.00')
            ->assertJsonPath('data.overall_alert_status', 'normal')
            ->assertJsonCount(2, 'data.alerts'); // Food ('warning' at 85%) and Entertainment ('exceeded' at 120%)

        $catProgressById = collect($progressResp->json('data.categories'))->keyBy('category_id');

        $this->assertSame('warning', $catProgressById->get($foodCat->id)['alert_status']);
        $this->assertSame('85.00', $catProgressById->get($foodCat->id)['utilization_percent']);
        $this->assertSame('300000.00', $catProgressById->get($foodCat->id)['remaining_amount']);

        $this->assertSame('normal', $catProgressById->get($transportCat->id)['alert_status']);
        $this->assertSame('30.00', $catProgressById->get($transportCat->id)['utilization_percent']);
        $this->assertSame('700000.00', $catProgressById->get($transportCat->id)['remaining_amount']);

        $this->assertSame('exceeded', $catProgressById->get($entertainmentCat->id)['alert_status']);
        $this->assertSame('120.00', $catProgressById->get($entertainmentCat->id)['utilization_percent']);
        $this->assertSame('-100000.00', $catProgressById->get($entertainmentCat->id)['remaining_amount']);
        $this->assertTrue($catProgressById->get($entertainmentCat->id)['is_over_budget']);
    }

    public function test_copy_previous_period_budget_and_privacy_isolation(): void
    {
        $owner = User::factory()->create(['name' => 'Ayah']);
        $memberA = User::factory()->create(['name' => 'Ibu']);
        $viewerB = User::factory()->create(['name' => 'Anak Viewer']);

        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Copy Anggaran',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        $invMember = $this->actingAs($owner, 'sanctum')->postJson("/api/v1/families/{$familyId}/invitations", [
            'role' => FamilyRoleSlug::MEMBER->value,
        ]);
        $this->actingAs($memberA, 'sanctum')->postJson('/api/v1/invitations/accept', [
            'invitation_code' => $invMember->json('data.invitation_code'),
        ]);

        $invViewer = $this->actingAs($owner, 'sanctum')->postJson("/api/v1/families/{$familyId}/invitations", [
            'role' => FamilyRoleSlug::VIEWER->value,
        ]);
        $this->actingAs($viewerB, 'sanctum')->postJson('/api/v1/invitations/accept', [
            'invitation_code' => $invViewer->json('data.invitation_code'),
        ]);

        $foodCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->firstOrFail();

        // 1. Create October 2026 Budget
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/budgets', [
            'name' => 'Anggaran Oktober 2026',
            'period_year' => 2026,
            'period_month' => 10,
            'total_amount' => '4000000.00',
            'details' => [
                [
                    'category_id' => $foodCat->id,
                    'amount' => '2500000.00',
                    'alert_threshold_percent' => 85,
                ],
            ],
        ])->assertCreated();

        // 2. Copy previous period into December 2026 automatically finding October 2026 as the latest prior budget
        $copyResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/budgets/copy-previous', [
            'target_year' => 2026,
            'target_month' => 12,
        ]);

        $copyResp->assertCreated()
            ->assertJsonPath('data.period_year', 2026)
            ->assertJsonPath('data.period_month', 12)
            ->assertJsonPath('data.total_amount', '4000000.00')
            ->assertJsonCount(1, 'data.details')
            ->assertJsonPath('data.details.0.category_id', $foodCat->id)
            ->assertJsonPath('data.details.0.amount', '2500000.00')
            ->assertJsonPath('data.details.0.alert_threshold_percent', 85);

        $decBudgetId = (int) $copyResp->json('data.id');

        // 3. Viewer cannot create, update, copy, or delete budgets (403)
        $this->actingAs($viewerB, 'sanctum')
            ->putJson("/api/v1/budgets/{$decBudgetId}", ['total_amount' => '9000000.00'])
            ->assertStatus(403);

        // 4. Private transaction by Member A does NOT leak into Viewer B's budget progress calculation
        $wallet = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Dompet Kas',
            'type' => 'cash',
            'initial_balance' => '5000000.00',
        ])->json('data');

        $this->actingAs($memberA, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'visibility' => 'private',
            'wallet_id' => $wallet['id'],
            'category_id' => $foodCat->id,
            'amount' => '500000.00',
            'transaction_date' => '2026-12-05 12:00:00',
            'description' => 'Makan Pribadi Ibu',
        ])->assertCreated();

        // Member A sees 500,000 spent in December budget progress
        $this->actingAs($memberA, 'sanctum')
            ->getJson("/api/v1/budgets/{$decBudgetId}/progress")
            ->assertOk()
            ->assertJsonPath('data.total_actual_spent', '500000.00');

        // Viewer B sees 0.00 spent in December budget progress
        $this->actingAs($viewerB, 'sanctum')
            ->getJson("/api/v1/budgets/{$decBudgetId}/progress")
            ->assertOk()
            ->assertJsonPath('data.total_actual_spent', '0.00');
    }
}
