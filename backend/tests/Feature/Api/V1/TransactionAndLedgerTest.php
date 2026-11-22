<?php

declare(strict_types=1);

namespace Tests\Feature\Api\V1;

use App\Enums\CategoryType;
use App\Enums\FamilyRoleSlug;
use App\Models\ActivityLog;
use App\Models\Category;
use App\Models\SyncOperation;
use App\Models\User;
use App\Models\Wallet;
use App\Models\WalletEntry;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Tests\TestCase;

class TransactionAndLedgerTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    public function test_income_expense_and_transfer_update_wallet_balances_atomically_via_immutable_ledger(): void
    {
        $owner = User::factory()->create(['name' => 'Ayah']);
        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Sejahtera',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        // Create Wallet A (BCA: Initial Balance = 5,000,000) and Wallet B (Dompet Tunai: Initial Balance = 500,000)
        $walletAResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'BCA Keluarga',
            'type' => 'bank',
            'initial_balance' => '5000000.00',
        ]);
        $walletAId = (int) $walletAResp->json('data.id');

        $walletBResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Dompet Tunai Rumah',
            'type' => 'cash',
            'initial_balance' => '500000.00',
        ]);
        $walletBId = (int) $walletBResp->json('data.id');

        $incomeCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::INCOME->value)
            ->firstOrFail();

        $expenseCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->firstOrFail();

        // 1. Record INCOME of 3,500,000.50 into Wallet A
        $incomeResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'income',
            'visibility' => 'shared',
            'wallet_id' => $walletAId,
            'category_id' => $incomeCat->id,
            'amount' => '3500000.50',
            'transaction_date' => '2026-11-22 08:00:00',
            'description' => 'Gaji Bulanan',
        ]);

        $incomeResp->assertCreated()
            ->assertJsonPath('data.type', 'income')
            ->assertJsonPath('data.amount', '3500000.50')
            ->assertJsonPath('data.wallet.cached_balance', '8500000.50')
            ->assertJsonCount(1, 'data.wallet_entries')
            ->assertJsonPath('data.wallet_entries.0.direction', 'credit')
            ->assertJsonPath('data.wallet_entries.0.balance_before', '5000000.00')
            ->assertJsonPath('data.wallet_entries.0.balance_after', '8500000.50');

        // 2. Record EXPENSE of 250,000.25 from Wallet B
        $expenseResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'visibility' => 'shared',
            'wallet_id' => $walletBId,
            'category_id' => $expenseCat->id,
            'amount' => '250000.25',
            'transaction_date' => '2026-11-22 09:00:00',
            'description' => 'Belanja Sayur & Lauk',
        ]);

        $expenseResp->assertCreated()
            ->assertJsonPath('data.type', 'expense')
            ->assertJsonPath('data.wallet.cached_balance', '249999.75')
            ->assertJsonCount(1, 'data.wallet_entries')
            ->assertJsonPath('data.wallet_entries.0.direction', 'debit')
            ->assertJsonPath('data.wallet_entries.0.balance_before', '500000.00')
            ->assertJsonPath('data.wallet_entries.0.balance_after', '249999.75');

        // 3. Record TRANSFER of 1,000,000.00 from Wallet A to Wallet B via POST /api/v1/transactions/transfer
        $transferResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions/transfer', [
            'wallet_id' => $walletAId,
            'destination_wallet_id' => $walletBId,
            'amount' => '1000000.00',
            'transaction_date' => '2026-11-22 10:00:00',
            'description' => 'Tarik tunai ATM untuk kas rumah',
        ]);

        // Wallet A expected: 8,500,000.50 - 1,000,000.00 = 7,500,000.50
        // Wallet B expected: 249,999.75 + 1,000,000.00 = 1,249,999.75
        $transferResp->assertCreated()
            ->assertJsonPath('data.type', 'transfer')
            ->assertJsonPath('data.wallet.cached_balance', '7500000.50')
            ->assertJsonPath('data.destination_wallet.cached_balance', '1249999.75')
            ->assertJsonCount(2, 'data.wallet_entries');

        // 4. Transfer to the exact same wallet must be rejected (422)
        $sameWalletTransfer = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions/transfer', [
            'wallet_id' => $walletAId,
            'destination_wallet_id' => $walletAId,
            'amount' => '100000.00',
        ]);
        $sameWalletTransfer->assertStatus(422)
            ->assertJsonPath('error_code', 'SAME_TRANSFER_WALLET');

        // 5. Category type mismatch (using income category for an expense transaction) must be rejected (422)
        $mismatchCat = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'wallet_id' => $walletAId,
            'category_id' => $incomeCat->id,
            'amount' => '50000.00',
        ]);
        $mismatchCat->assertStatus(422)
            ->assertJsonPath('error_code', 'CATEGORY_TYPE_MISMATCH');
    }

    public function test_editing_deleting_and_restoring_transactions_creates_immutable_reversal_and_replacement_entries(): void
    {
        $owner = User::factory()->create();
        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Ledger Reversal',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        $wallet1 = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Bank Mandiri',
            'type' => 'bank',
            'initial_balance' => '2000000.00',
        ])->json('data');

        $wallet2 = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'GoPay',
            'type' => 'e-wallet',
            'initial_balance' => '1000000.00',
        ])->json('data');

        $expenseCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->firstOrFail();

        // 1. Create Expense of 300,000 on Wallet 1 -> Wallet 1 balance becomes 1,700,000.00
        $txResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'wallet_id' => $wallet1['id'],
            'category_id' => $expenseCat->id,
            'amount' => '300000.00',
            'description' => 'Makan Malam Keluarga',
        ]);
        $txUuid = (string) $txResp->json('data.uuid');
        $txId = (int) $txResp->json('data.id');

        $this->assertSame('1700000.00', Wallet::findOrFail($wallet1['id'])->cached_balance);

        // 2. EDIT transaction: change amount to 450,000 AND move wallet from Wallet 1 to Wallet 2
        // Expected:
        // - Wallet 1 gets a CREDIT reversal of 300,000 -> Wallet 1 balance returns to 2,000,000.00
        // - Wallet 2 gets a DEBIT replacement entry of 450,000 -> Wallet 2 balance becomes 550,000.00
        $updateResp = $this->actingAs($owner, 'sanctum')->putJson("/api/v1/transactions/{$txUuid}", [
            'wallet_id' => $wallet2['id'],
            'amount' => '450000.00',
            'description' => 'Makan Malam Keluarga (Koreksi ke GoPay)',
        ]);

        $updateResp->assertOk()
            ->assertJsonPath('data.amount', '450000.00')
            ->assertJsonPath('data.wallet_id', $wallet2['id'])
            ->assertJsonPath('data.revision', 2)
            ->assertJsonCount(3, 'data.wallet_entries'); // 1 original + 1 reversal on Wallet 1 + 1 replacement on Wallet 2

        $this->assertSame('2000000.00', Wallet::findOrFail($wallet1['id'])->cached_balance);
        $this->assertSame('550000.00', Wallet::findOrFail($wallet2['id'])->cached_balance);

        // Verify Wallet 1 balance summary shows 300,000 credit (reversal) and 300,000 debit (original)
        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/wallets/{$wallet1['id']}/balance")
            ->assertOk()
            ->assertJsonPath('data.initial_balance', '2000000.00')
            ->assertJsonPath('data.total_credit', '300000.00')
            ->assertJsonPath('data.total_debit', '300000.00')
            ->assertJsonPath('data.calculated_balance', '2000000.00')
            ->assertJsonPath('data.is_reconciled', true);

        // 3. DELETE transaction: soft-deletes transaction and reverses the 450,000 debit on Wallet 2
        // Expected: Wallet 2 balance returns to 1,000,000.00
        $deleteResp = $this->actingAs($owner, 'sanctum')
            ->deleteJson("/api/v1/transactions/{$txUuid}");
        $deleteResp->assertOk();

        $this->assertSoftDeleted('transactions', ['id' => $txId]);
        $this->assertSame('1000000.00', Wallet::findOrFail($wallet2['id'])->cached_balance);

        // Verify tombstone was written to sync_operations
        $this->assertTrue(
            SyncOperation::query()
                ->where('entity_uuid', $txUuid)
                ->where('action', 'delete')
                ->exists()
        );

        // 4. RESTORE transaction: restores transaction and writes replacement 450,000 debit entry on Wallet 2
        // Expected: Wallet 2 balance becomes 550,000.00 again, total entries for transaction = 5
        $restoreResp = $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/transactions/{$txUuid}/restore");

        $restoreResp->assertOk()
            ->assertJsonPath('data.is_deleted', false)
            ->assertJsonPath('data.wallet.cached_balance', '550000.00')
            ->assertJsonCount(5, 'data.wallet_entries');

        $this->assertSame(5, WalletEntry::query()->where('transaction_id', $txId)->count());

        // Verify audit logs captured created, updated, deleted, and restored actions
        $loggedActions = ActivityLog::query()
            ->where('auditable_uuid', $txUuid)
            ->pluck('action')
            ->all();

        $this->assertContains('transaction.created', $loggedActions);
        $this->assertContains('transaction.updated', $loggedActions);
        $this->assertContains('transaction.deleted', $loggedActions);
        $this->assertContains('transaction.restored', $loggedActions);
    }

    public function test_transfer_correction_and_deletion_reverses_both_source_and_destination_wallets_accurately(): void
    {
        $owner = User::factory()->create();
        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Transfer Reversal',
            'set_as_default' => true,
        ]);

        $walletA = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'BNI',
            'type' => 'bank',
            'initial_balance' => '3000000.00',
        ])->json('data');

        $walletB = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'OVO',
            'type' => 'e-wallet',
            'initial_balance' => '200000.00',
        ])->json('data');

        // 1. Transfer 500,000 from Wallet A to Wallet B
        // Wallet A -> 2,500,000.00 | Wallet B -> 700,000.00
        $transferResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions/transfer', [
            'wallet_id' => $walletA['id'],
            'destination_wallet_id' => $walletB['id'],
            'amount' => '500000.00',
            'description' => 'Topup OVO',
        ]);
        $txUuid = (string) $transferResp->json('data.uuid');

        $this->assertSame('2500000.00', Wallet::findOrFail($walletA['id'])->cached_balance);
        $this->assertSame('700000.00', Wallet::findOrFail($walletB['id'])->cached_balance);

        // 2. Edit transfer amount to 800,000
        // Wallet A -> 3,000,000 - 800,000 = 2,200,000.00
        // Wallet B -> 200,000 + 800,000 = 1,000,000.00
        $this->actingAs($owner, 'sanctum')->putJson("/api/v1/transactions/{$txUuid}", [
            'amount' => '800000.00',
        ])->assertOk();

        $this->assertSame('2200000.00', Wallet::findOrFail($walletA['id'])->cached_balance);
        $this->assertSame('1000000.00', Wallet::findOrFail($walletB['id'])->cached_balance);

        // 3. Delete transfer
        // Wallet A -> 3,000,000.00 | Wallet B -> 200,000.00
        $this->actingAs($owner, 'sanctum')->deleteJson("/api/v1/transactions/{$txUuid}")
            ->assertOk();

        $this->assertSame('3000000.00', Wallet::findOrFail($walletA['id'])->cached_balance);
        $this->assertSame('200000.00', Wallet::findOrFail($walletB['id'])->cached_balance);
    }

    public function test_idempotency_key_prevents_duplicate_transactions_and_double_balance_deductions(): void
    {
        $owner = User::factory()->create();
        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Idempotent',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        $wallet = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'BRI',
            'type' => 'bank',
            'initial_balance' => '1000000.00',
        ])->json('data');

        $expenseCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->firstOrFail();

        $idempotencyKey = (string) Str::uuid7();
        $payload = [
            'type' => 'expense',
            'wallet_id' => $wallet['id'],
            'category_id' => $expenseCat->id,
            'amount' => '200000.00',
            'description' => 'Bayar Internet Fiber',
        ];

        // First request executes normally
        $firstResponse = $this->actingAs($owner, 'sanctum')
            ->withHeader('X-Idempotency-Key', $idempotencyKey)
            ->postJson('/api/v1/transactions', $payload);

        $firstResponse->assertCreated();
        $firstTxUuid = (string) $firstResponse->json('data.uuid');

        // Second request with identical X-Idempotency-Key and payload returns replayed response without duplicating
        $secondResponse = $this->actingAs($owner, 'sanctum')
            ->withHeader('X-Idempotency-Key', $idempotencyKey)
            ->postJson('/api/v1/transactions', $payload);

        $secondResponse->assertCreated()
            ->assertHeader('X-Idempotent-Replay', 'true')
            ->assertJsonPath('data.uuid', $firstTxUuid);

        // Balance must only be deducted once (1,000,000 - 200,000 = 800,000.00)
        $this->assertSame('800000.00', Wallet::findOrFail($wallet['id'])->cached_balance);
        $this->assertDatabaseCount('transactions', 1);
        $this->assertDatabaseCount('wallet_entries', 1);

        // Reusing the exact same X-Idempotency-Key with a different payload must return 409 Conflict
        $mismatchResponse = $this->actingAs($owner, 'sanctum')
            ->withHeader('X-Idempotency-Key', $idempotencyKey)
            ->postJson('/api/v1/transactions', array_merge($payload, [
                'amount' => '999000.00',
            ]));

        $mismatchResponse->assertStatus(409)
            ->assertJsonPath('error_code', 'IDEMPOTENCY_KEY_PAYLOAD_MISMATCH');
    }

    public function test_wallet_reconciliation_endpoint_detects_and_repairs_cached_balance_discrepancy(): void
    {
        $owner = User::factory()->create();
        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Rekonsiliasi',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        $wallet = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Dompet Rekonsiliasi',
            'type' => 'cash',
            'initial_balance' => '500000.00',
        ])->json('data');

        $incomeCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::INCOME->value)
            ->firstOrFail();

        $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'income',
            'wallet_id' => $wallet['id'],
            'category_id' => $incomeCat->id,
            'amount' => '250000.00',
            'description' => 'Bonus',
        ])->assertCreated();

        // Simulate raw database drift on cached_balance outside Eloquent
        DB::table('wallets')->where('id', $wallet['id'])->update(['cached_balance' => '12345.00']);

        // Check /balance detects discrepancy
        $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/wallets/{$wallet['id']}/balance")
            ->assertOk()
            ->assertJsonPath('data.calculated_balance', '750000.00')
            ->assertJsonPath('data.cached_balance', '12345.00')
            ->assertJsonPath('data.is_reconciled', false);

        // Run POST /wallets/{id}/reconcile to repair cached_balance from ledger
        $this->actingAs($owner, 'sanctum')
            ->postJson("/api/v1/wallets/{$wallet['id']}/reconcile")
            ->assertOk()
            ->assertJsonPath('data.was_discrepant', true)
            ->assertJsonPath('data.previous_cached_balance', '12345.00')
            ->assertJsonPath('data.calculated_balance', '750000.00')
            ->assertJsonPath('data.cached_balance', '750000.00')
            ->assertJsonPath('data.is_reconciled', true);
    }

    public function test_private_transactions_and_attachments_are_isolated_from_unauthorized_members_and_other_families(): void
    {
        Storage::fake('private');

        $owner = User::factory()->create(['name' => 'Ayah']);
        $member = User::factory()->create(['name' => 'Anak']);
        $viewer = User::factory()->create(['name' => 'Kakek']);
        $stranger = User::factory()->create(['name' => 'Keluarga Lain']);

        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Privasi',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        $this->actingAs($stranger, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Asing',
            'set_as_default' => true,
        ]);

        // Invite member and viewer
        $invMember = $this->actingAs($owner, 'sanctum')->postJson("/api/v1/families/{$familyId}/invitations", [
            'role' => FamilyRoleSlug::MEMBER->value,
        ]);
        $this->actingAs($member, 'sanctum')->postJson('/api/v1/invitations/accept', [
            'invitation_code' => $invMember->json('data.invitation_code'),
        ]);

        $invViewer = $this->actingAs($owner, 'sanctum')->postJson("/api/v1/families/{$familyId}/invitations", [
            'role' => FamilyRoleSlug::VIEWER->value,
        ]);
        $this->actingAs($viewer, 'sanctum')->postJson('/api/v1/invitations/accept', [
            'invitation_code' => $invViewer->json('data.invitation_code'),
        ]);

        $wallet = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'Kas Keluarga',
            'type' => 'cash',
            'initial_balance' => '2000000.00',
        ])->json('data');

        $expenseCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->firstOrFail();

        // 1. Viewer CANNOT create transactions
        $this->actingAs($viewer, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'wallet_id' => $wallet['id'],
            'category_id' => $expenseCat->id,
            'amount' => '50000.00',
        ])->assertStatus(403);

        // 2. Member creates a PRIVATE transaction and uploads an attachment
        $privateTxResp = $this->actingAs($member, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'visibility' => 'private',
            'wallet_id' => $wallet['id'],
            'category_id' => $expenseCat->id,
            'amount' => '150000.00',
            'description' => 'Pengeluaran Pribadi Anak',
        ]);
        $privateTxResp->assertCreated();
        $privateTxUuid = (string) $privateTxResp->json('data.uuid');

        $file = UploadedFile::fake()->create('struk-belanja.pdf', 120, 'application/pdf');
        $uploadResp = $this->actingAs($member, 'sanctum')
            ->postJson("/api/v1/transactions/{$privateTxUuid}/attachments", [
                'file' => $file,
            ]);
        $uploadResp->assertCreated();
        $attachmentUuid = (string) $uploadResp->json('data.uuid');

        // 3. Viewer (same family, no transaction.view_private) CANNOT see the private transaction in list, detail, or download attachment
        $viewerList = $this->actingAs($viewer, 'sanctum')->getJson('/api/v1/transactions');
        $viewerList->assertOk()->assertJsonCount(0, 'data');

        $this->actingAs($viewer, 'sanctum')
            ->getJson("/api/v1/transactions/{$privateTxUuid}")
            ->assertStatus(403);

        $this->actingAs($viewer, 'sanctum')
            ->get("/api/v1/attachments/{$attachmentUuid}/download")
            ->assertStatus(403);

        // 4. Member (the owner of the private transaction) and Family Owner CAN view and download the attachment
        $this->actingAs($member, 'sanctum')
            ->get("/api/v1/attachments/{$attachmentUuid}/download")
            ->assertOk();

        $this->actingAs($owner, 'sanctum')
            ->get("/api/v1/attachments/{$attachmentUuid}/download")
            ->assertOk();

        // 5. Stranger from another family CANNOT access the transaction or attachment
        $this->actingAs($stranger, 'sanctum')
            ->getJson("/api/v1/transactions/{$privateTxUuid}")
            ->assertStatus(404);

        $this->actingAs($stranger, 'sanctum')
            ->get("/api/v1/attachments/{$attachmentUuid}/download")
            ->assertStatus(403);
    }
}
