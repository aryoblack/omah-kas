<?php

declare(strict_types=1);

namespace Tests\Feature\Api\V1;

use App\Enums\CategoryType;
use App\Models\Category;
use App\Models\User;
use App\Models\Wallet;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class PlanningModulesAndHardeningTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    public function test_savings_goals_contributions_traceability_without_increasing_household_expenses_and_completion_notification(): void
    {
        $owner = User::factory()->create(['name' => 'Ayah']);
        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Tabungan',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        $sourceWallet = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'BCA Operasional',
            'type' => 'bank',
            'initial_balance' => '10000000.00',
        ])->json('data');

        $savingsWallet = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Tabungan Pendidikan Anak',
            'type' => 'savings',
            'initial_balance' => '0.00',
        ])->json('data');

        // 1. Create a Savings Goal linked to savingsWallet with target = 2,000,000.00
        $goalResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/savings-goals', [
            'name' => 'Dana Masuk SD',
            'linked_wallet_id' => $savingsWallet['id'],
            'target_amount' => '2000000.00',
            'target_date' => '2027-06-01',
        ]);

        $goalResp->assertCreated()
            ->assertJsonPath('data.target_amount', '2000000.00')
            ->assertJsonPath('data.current_amount', '0.00')
            ->assertJsonPath('data.status', 'active');

        $goalId = (int) $goalResp->json('data.id');

        // 2. Deposit 2,000,000.00 from sourceWallet into the Savings Goal
        // Expected:
        // - Creates an internal atomic TRANSFER from sourceWallet to savingsWallet
        // - sourceWallet balance -> 8,000,000.00 | savingsWallet balance -> 2,000,000.00
        // - Does NOT count as household expense in /reports/summary!
        // - Goal status becomes 'completed' (100.00%) and triggers a notification
        $entryResp = $this->actingAs($owner, 'sanctum')->postJson("/api/v1/savings-goals/{$goalId}/entries", [
            'wallet_id' => $sourceWallet['id'],
            'direction' => 'credit',
            'amount' => '2000000.00',
            'notes' => 'Setoran penuh dana pendidikan',
        ]);

        $entryResp->assertCreated()
            ->assertJsonPath('data.amount', '2000000.00')
            ->assertJsonPath('data.goal.current_amount', '2000000.00')
            ->assertJsonPath('data.goal.progress_percent', '100.00')
            ->assertJsonPath('data.goal.status', 'completed');

        $this->assertNotNull($entryResp->json('data.transaction_id'));
        $this->assertSame('8000000.00', Wallet::findOrFail($sourceWallet['id'])->cached_balance);
        $this->assertSame('2000000.00', Wallet::findOrFail($savingsWallet['id'])->cached_balance);

        // Verify internal transfer to savings goal did NOT count as household expense
        $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/reports/summary')
            ->assertOk()
            ->assertJsonPath('data.total_expense', '0.00')
            ->assertJsonPath('data.transfer_volume', '2000000.00');

        // Verify completion notification was created and can be marked as read
        $notifList = $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/notifications?unread_only=true');
        $notifList->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.type', 'savings.goal_completed');

        $notifId = (int) $notifList->json('data.0.id');
        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/notifications/{$notifId}/read")
            ->assertOk();

        $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/notifications?unread_only=true')
            ->assertOk()
            ->assertJsonCount(0, 'data');
    }

    public function test_debts_and_receivables_payment_consistency_and_overpayment_protection(): void
    {
        $owner = User::factory()->create(['name' => 'Ayah']);
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Utang',
            'set_as_default' => true,
        ]);

        $wallet = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'BCA Utama',
            'type' => 'bank',
            'initial_balance' => '5000000.00',
        ])->json('data');

        // 1. Create a payable debt of 1,500,000.00
        $debtResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/debts', [
            'type' => 'payable',
            'counterparty_name' => 'Koperasi Kantor',
            'principal_amount' => '1500000.00',
            'start_date' => '2026-11-01',
            'due_date' => '2026-12-31',
        ]);

        $debtResp->assertCreated()
            ->assertJsonPath('data.principal_amount', '1500000.00')
            ->assertJsonPath('data.remaining_amount', '1500000.00')
            ->assertJsonPath('data.status', 'active');

        $debtId = (int) $debtResp->json('data.id');

        // 2. First installment payment of 500,000.00 from wallet -> remaining = 1,000,000.00, wallet = 4,500,000.00
        $pay1 = $this->actingAs($owner, 'sanctum')->postJson("/api/v1/debts/{$debtId}/payments", [
            'wallet_id' => $wallet['id'],
            'amount' => '500000.00',
            'notes' => 'Cicilan ke-1',
        ]);

        $pay1->assertCreated()
            ->assertJsonPath('data.debt.remaining_amount', '1000000.00')
            ->assertJsonPath('data.debt.paid_amount', '500000.00')
            ->assertJsonPath('data.debt.status', 'active');

        $this->assertSame('4500000.00', Wallet::findOrFail($wallet['id'])->cached_balance);

        // 3. Attempting to pay 1,200,000.00 (which exceeds remaining 1,000,000.00) without allow_overpayment MUST be rejected!
        $overpayAttempt = $this->actingAs($owner, 'sanctum')->postJson("/api/v1/debts/{$debtId}/payments", [
            'wallet_id' => $wallet['id'],
            'amount' => '1200000.00',
        ]);

        $overpayAttempt->assertStatus(422)
            ->assertJsonPath('error_code', 'DEBT_OVERPAYMENT_FORBIDDEN');

        // 4. Paying exact remaining balance (1,000,000.00) marks debt as 'paid'
        $pay2 = $this->actingAs($owner, 'sanctum')->postJson("/api/v1/debts/{$debtId}/payments", [
            'wallet_id' => $wallet['id'],
            'amount' => '1000000.00',
            'notes' => 'Pelunasan',
        ]);

        $pay2->assertCreated()
            ->assertJsonPath('data.debt.remaining_amount', '0.00')
            ->assertJsonPath('data.debt.status', 'paid');

        // Paying an already paid debt is rejected
        $this->actingAs($owner, 'sanctum')->postJson("/api/v1/debts/{$debtId}/payments", [
            'amount' => '100000.00',
        ])->assertStatus(422)
            ->assertJsonPath('error_code', 'DEBT_ALREADY_PAID');
    }

    public function test_bills_recurring_transaction_execution_and_security_headers_xss_sanitization(): void
    {
        $owner = User::factory()->create(['name' => 'Ayah']);
        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Tagihan',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        $wallet = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Mandiri Otomatis',
            'type' => 'bank',
            'initial_balance' => '3000000.00',
        ])->json('data');

        $utilityCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->firstOrFail();

        // 1. Create a Bill with embedded HTML/script tags to verify XSS sanitization & security headers
        $billResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/bills', [
            'category_id' => $utilityCat->id,
            'default_wallet_id' => $wallet['id'],
            'name' => '<script>alert(1)</script>Tagihan Listrik PLN',
            'amount' => '450000.00',
            'due_day' => 20,
            'frequency' => 'monthly',
            'next_due_date' => '2026-12-20',
            'remind_days_before' => 3,
        ]);

        $billResp->assertCreated()
            ->assertHeader('X-Content-Type-Options', 'nosniff')
            ->assertHeader('X-Frame-Options', 'DENY')
            ->assertJsonPath('data.name', 'alert(1)Tagihan Listrik PLN');

        // 2. Create and execute a Recurring Transaction
        $recurringResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/recurring-transactions', [
            'wallet_id' => $wallet['id'],
            'category_id' => $utilityCat->id,
            'type' => 'expense',
            'amount' => '350000.00',
            'frequency' => 'monthly',
            'next_run_date' => '2026-11-22',
            'description' => 'Langganan Internet Bulanan',
        ]);

        $recurringResp->assertCreated();
        $recurringId = (int) $recurringResp->json('data.id');

        // Execute the recurring transaction -> deducts 350,000 from wallet (3,000,000 -> 2,650,000) and advances next_run_date to 2026-12-22
        $runResp = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/recurring-transactions/{$recurringId}/run");

        $runResp->assertCreated()
            ->assertJsonPath('data.transaction.amount', '350000.00')
            ->assertJsonPath('data.recurring.next_run_date', '2026-12-22');

        $this->assertSame('2650000.00', Wallet::findOrFail($wallet['id'])->cached_balance);

        // 3. Update & Delete Recurring Transaction
        $this->actingAs($owner, 'sanctum')
            ->putJson("/api/v1/recurring-transactions/{$recurringId}", [
                'description' => 'Langganan Internet Fiber',
                'amount' => '400000.00',
                'frequency' => 'monthly',
            ])
            ->assertOk()
            ->assertJsonPath('data.description', 'Langganan Internet Fiber')
            ->assertJsonPath('data.amount', '400000.00');

        $this->actingAs($owner, 'sanctum')
            ->deleteJson("/api/v1/recurring-transactions/{$recurringId}")
            ->assertOk();
    }
}
