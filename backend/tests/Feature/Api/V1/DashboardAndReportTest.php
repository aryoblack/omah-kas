<?php

declare(strict_types=1);

namespace Tests\Feature\Api\V1;

use App\Enums\CategoryType;
use App\Enums\FamilyRoleSlug;
use App\Models\Budget;
use App\Models\Category;
use App\Models\FamilyMember;
use App\Models\SavingsGoal;
use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class DashboardAndReportTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    public function test_dashboard_and_reports_aggregate_income_expense_categories_wallets_and_exclude_transfers(): void
    {
        $owner = User::factory()->create(['name' => 'Ayah Budi']);
        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Laporan',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        // Wallet 1 (Included in total): Initial Balance = 10,000,000
        $wallet1 = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'BCA Utama',
            'type' => 'bank',
            'initial_balance' => '10000000.00',
            'is_excluded_from_total' => false,
        ])->json('data');

        // Wallet 2 (Included in total): Initial Balance = 1,000,000
        $wallet2 = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Dompet Tunai',
            'type' => 'cash',
            'initial_balance' => '1000000.00',
            'is_excluded_from_total' => false,
        ])->json('data');

        // Wallet 3 (Excluded from total, e.g., Dana Darurat Terkunci): Initial Balance = 50,000,000
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Deposito Dana Darurat',
            'type' => 'savings',
            'initial_balance' => '50000000.00',
            'is_excluded_from_total' => true,
        ]);

        $salaryCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::INCOME->value)
            ->where('name', 'Gaji & Upah')
            ->firstOrFail();

        $foodCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->where('name', 'Makanan & Kebutuhan Dapur')
            ->firstOrFail();

        $utilityCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->where('name', 'Rumah & Tagihan Utilitas')
            ->firstOrFail();

        // Create a monthly budget (5,000,000) and a savings goal (20,000,000 target, 5,000,000 current)
        Budget::query()->create([
            'family_id' => $familyId,
            'created_by_user_id' => $owner->id,
            'name' => 'Anggaran November 2026',
            'period_year' => 2026,
            'period_month' => 11,
            'total_amount' => '5000000.00',
        ]);

        SavingsGoal::query()->create([
            'family_id' => $familyId,
            'created_by_user_id' => $owner->id,
            'name' => 'Liburan Keluarga',
            'target_amount' => '20000000.00',
            'current_amount' => '5000000.00',
            'status' => 'active',
        ]);

        // 1. Income: 8,000,000 on 2026-11-10
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'income',
            'wallet_id' => $wallet1['id'],
            'category_id' => $salaryCat->id,
            'amount' => '8000000.00',
            'transaction_date' => '2026-11-10 09:00:00',
            'description' => 'Gaji November',
        ])->assertCreated();

        // 2. Expense 1 (Food): 1,500,000 on 2026-11-12
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'wallet_id' => $wallet1['id'],
            'category_id' => $foodCat->id,
            'amount' => '1500000.00',
            'transaction_date' => '2026-11-12 12:00:00',
            'description' => 'Belanja Bulanan Supermarket',
        ])->assertCreated();

        // 3. Expense 2 (Utilities): 500,000 on 2026-11-15
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'wallet_id' => $wallet2['id'],
            'category_id' => $utilityCat->id,
            'amount' => '500000.00',
            'transaction_date' => '2026-11-15 14:00:00',
            'description' => 'Listrik & Air',
        ])->assertCreated();

        // 4. Transfer: 2,000,000 from Wallet 1 to Wallet 2 on 2026-11-16
        // MUST NOT increase family income or family expense!
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions/transfer', [
            'wallet_id' => $wallet1['id'],
            'destination_wallet_id' => $wallet2['id'],
            'amount' => '2000000.00',
            'transaction_date' => '2026-11-16 15:00:00',
            'description' => 'Isi Kas Tunai',
        ])->assertCreated();

        // 5. Verify GET /api/v1/dashboard for November 2026
        // Included balance: (10,000,000 + 1,000,000) + 8,000,000 - 2,000,000 = 17,000,000.00
        // All wallets balance: 17,000,000 + 50,000,000 = 67,000,000.00
        // Income: 8,000,000.00 | Expense: 2,000,000.00 | Net Cashflow: 6,000,000.00
        // Budget remaining: 5,000,000 - 2,000,000 = 3,000,000.00 (40.00% utilization)
        $dashboardResp = $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/dashboard?year=2026&month=11');

        $dashboardResp->assertOk()
            ->assertJsonPath('data.total_balance', '17000000.00')
            ->assertJsonPath('data.total_all_wallets_balance', '67000000.00')
            ->assertJsonPath('data.income', '8000000.00')
            ->assertJsonPath('data.expense', '2000000.00')
            ->assertJsonPath('data.net_cashflow', '6000000.00')
            ->assertJsonPath('data.transfer_volume', '2000000.00')
            ->assertJsonPath('data.savings_rate_percent', '75.00')
            ->assertJsonPath('data.budget_progress.has_budget', true)
            ->assertJsonPath('data.budget_progress.budgeted_amount', '5000000.00')
            ->assertJsonPath('data.budget_progress.spent_amount', '2000000.00')
            ->assertJsonPath('data.budget_progress.remaining_amount', '3000000.00')
            ->assertJsonPath('data.budget_progress.utilization_percent', '40.00')
            ->assertJsonPath('data.savings_progress.overall_progress_percent', '25.00')
            ->assertJsonCount(2, 'data.expense_categories')
            ->assertJsonCount(4, 'data.recent_transactions');

        // 6. Verify GET /api/v1/dashboard/cashflow (and /reports/income-expense)
        $cashflowResp = $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/dashboard/cashflow?year=2026&month=11&group_by=day');

        $cashflowResp->assertOk()
            ->assertJsonPath('data.total_income', '8000000.00')
            ->assertJsonPath('data.total_expense', '2000000.00')
            ->assertJsonPath('data.net_cashflow', '6000000.00')
            ->assertJsonCount(3, 'data.series'); // 2026-11-10, 2026-11-12, 2026-11-15 (transfer day 2026-11-16 excluded!)

        // 7. Verify GET /api/v1/reports/categories (Food = 75.00%, Utilities = 25.00%)
        $catReportResp = $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/reports/categories?year=2026&month=11&type=expense');

        $catReportResp->assertOk()
            ->assertJsonPath('data.grand_total', '2000000.00')
            ->assertJsonPath('data.categories.0.name', 'Makanan & Kebutuhan Dapur')
            ->assertJsonPath('data.categories.0.total_amount', '1500000.00')
            ->assertJsonPath('data.categories.0.percentage', '75.00')
            ->assertJsonPath('data.categories.1.name', 'Rumah & Tagihan Utilitas')
            ->assertJsonPath('data.categories.1.total_amount', '500000.00')
            ->assertJsonPath('data.categories.1.percentage', '25.00');

        // 8. Verify PDF and Excel (.xlsx) Exports
        $pdfExport = $this->actingAs($owner, 'sanctum')
            ->get('/api/v1/reports/export/pdf?year=2026&month=11');
        $pdfExport->assertOk()
            ->assertHeader('Content-Type', 'application/pdf');
        $this->assertStringStartsWith('%PDF-1.4', (string) $pdfExport->getContent());

        $excelExport = $this->actingAs($owner, 'sanctum')
            ->get('/api/v1/reports/export/excel?year=2026&month=11');
        $excelExport->assertOk()
            ->assertHeader('Content-Type', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');

        $xlsxBinary = (string) $excelExport->getContent();
        $this->assertStringStartsWith("PK\x03\x04", $xlsxBinary);

        $tmpXlsx = tempnam(sys_get_temp_dir(), 'test_xlsx_');
        file_put_contents($tmpXlsx, $xlsxBinary);
        $zip = new \ZipArchive;
        $this->assertTrue($zip->open($tmpXlsx) === true);
        $sheet1 = (string) $zip->getFromName('xl/worksheets/sheet1.xml');
        $sheet2 = (string) $zip->getFromName('xl/worksheets/sheet2.xml');
        $sheet3 = (string) $zip->getFromName('xl/worksheets/sheet3.xml');
        $zip->close();
        @unlink($tmpXlsx);

        $this->assertStringContainsString('Total Pemasukan', $sheet1);
        $this->assertStringContainsString('Makanan &amp; Kebutuhan Dapur', $sheet2);
        $this->assertStringContainsString('Ayah Budi', $sheet3);
    }

    public function test_reports_and_dashboard_strictly_respect_private_visibility_and_permissions(): void
    {
        $owner = User::factory()->create(['name' => 'Ayah']);
        $memberA = User::factory()->create(['name' => 'Ibu']);
        $memberB = User::factory()->create(['name' => 'Anak']);

        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Privasi Laporan',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        // Invite memberA and memberB as regular 'member' (no transaction.view_private permission)
        foreach ([$memberA, $memberB] as $invitee) {
            $inv = $this->actingAs($owner, 'sanctum')->postJson("/api/v1/families/{$familyId}/invitations", [
                'role' => FamilyRoleSlug::MEMBER->value,
            ]);
            $this->actingAs($invitee, 'sanctum')->postJson('/api/v1/invitations/accept', [
                'invitation_code' => $inv->json('data.invitation_code'),
            ]);
        }

        // Shared Wallet (Initial: 5,000,000) & Owner Private Wallet (Initial: 20,000,000)
        $sharedWallet = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Kas Bersama',
            'type' => 'cash',
            'visibility' => 'shared',
            'initial_balance' => '5000000.00',
        ])->json('data');

        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Rekening Pribadi Ayah',
            'type' => 'bank',
            'visibility' => 'private',
            'initial_balance' => '20000000.00',
        ]);

        $expenseCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->firstOrFail();

        // Member A records a SHARED expense of 400,000
        $this->actingAs($memberA, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'visibility' => 'shared',
            'wallet_id' => $sharedWallet['id'],
            'category_id' => $expenseCat->id,
            'amount' => '400000.00',
            'transaction_date' => '2026-11-20 10:00:00',
            'description' => 'Belanja Dapur Bersama',
        ])->assertCreated();

        // Member A also records a PRIVATE expense of 600,000
        $this->actingAs($memberA, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'visibility' => 'private',
            'wallet_id' => $sharedWallet['id'],
            'category_id' => $expenseCat->id,
            'amount' => '600000.00',
            'transaction_date' => '2026-11-20 11:00:00',
            'description' => 'Pengeluaran Pribadi Ibu',
        ])->assertCreated();

        // 1. Member A views reports -> sees BOTH her shared (400,000) and her own private (600,000) = 1,000,000.00
        // And sees only the Shared Wallet balance (5,000,000 - 1,000,000 = 4,000,000.00), NOT Owner's 20,000,000 private wallet
        $memberASummary = $this->actingAs($memberA, 'sanctum')
            ->getJson('/api/v1/reports/summary?year=2026&month=11');
        $memberASummary->assertOk()
            ->assertJsonPath('data.total_expense', '1000000.00')
            ->assertJsonPath('data.total_balance', '4000000.00');

        // 2. Member B views reports -> MUST ONLY see Member A's shared expense (400,000.00).
        // Member A's 600,000 private expense MUST NOT leak in summary, categories, or member report!
        $memberBSummary = $this->actingAs($memberB, 'sanctum')
            ->getJson('/api/v1/reports/summary?year=2026&month=11');
        $memberBSummary->assertOk()
            ->assertJsonPath('data.total_expense', '400000.00');

        $memberBMemberReport = $this->actingAs($memberB, 'sanctum')
            ->getJson('/api/v1/reports/members?year=2026&month=11');
        $memberBMemberReport->assertOk();

        $membersPayload = collect($memberBMemberReport->json('data.members'))->keyBy('user_id');
        $this->assertSame('400000.00', $membersPayload->get($memberA->id)['total_expense']);

        // 3. Owner (who has transaction.view_private) sees 1,000,000.00 total expense AND 24,000,000.00 total balance
        $ownerSummary = $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/reports/summary?year=2026&month=11');
        $ownerSummary->assertOk()
            ->assertJsonPath('data.total_expense', '1000000.00')
            ->assertJsonPath('data.total_balance', '24000000.00');

        // 4. Member without report.export permission cannot export PDF/Excel (403)
        $this->actingAs($memberB, 'sanctum')
            ->getJson('/api/v1/reports/export/pdf')
            ->assertStatus(403)
            ->assertJsonPath('error_code', 'FORBIDDEN_REPORT_EXPORT');

        // 5. Revoke report.view via custom_permissions on Member B -> dashboard & reports must return 403
        FamilyMember::query()
            ->where('family_id', $familyId)
            ->where('user_id', $memberB->id)
            ->update([
                'custom_permissions_json' => ['report.view' => false],
            ]);

        $this->actingAs($memberB, 'sanctum')
            ->getJson('/api/v1/dashboard')
            ->assertStatus(403)
            ->assertJsonPath('error_code', 'FORBIDDEN_REPORT_ACCESS');
    }
}
