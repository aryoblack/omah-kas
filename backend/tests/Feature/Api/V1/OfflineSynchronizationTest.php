<?php

declare(strict_types=1);

namespace Tests\Feature\Api\V1;

use App\Enums\CategoryType;
use App\Enums\FamilyRoleSlug;
use App\Models\Category;
use App\Models\User;
use App\Models\Wallet;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Tests\TestCase;

class OfflineSynchronizationTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    public function test_device_registration_push_idempotency_non_blocking_batch_pull_cursor_and_acknowledge(): void
    {
        $owner = User::factory()->create(['name' => 'Ayah']);
        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Sync',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        // 1. Register Device A and Device B
        $regDeviceA = $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/sync/register-device', [
                'device_identifier' => 'device-a-pixel',
                'device_name' => 'Pixel 9 Ayah',
                'platform' => 'android',
            ]);

        $regDeviceA->assertOk()
            ->assertJsonPath('data.device.device_identifier', 'device-a-pixel')
            ->assertJsonPath('data.cursor.last_acknowledged_cursor', 0);

        $wallet = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/wallets', [
            'name' => 'BCA Keluarga',
            'type' => 'bank',
            'initial_balance' => '5000000.00',
        ])->json('data');

        $expenseCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::EXPENSE->value)
            ->firstOrFail();

        $incomeCat = Category::query()
            ->where('family_id', $familyId)
            ->where('type', CategoryType::INCOME->value)
            ->firstOrFail();

        // 2. Push a batch of 3 operations from Device A:
        // - Op 1 (Valid Expense 200,000) -> should be 'applied'
        // - Op 2 (Invalid Expense using Income Category) -> should be 'rejected' WITHOUT blocking Op 3
        // - Op 3 (Valid Expense 100,000) -> should be 'applied'
        $op1Uuid = (string) Str::uuid7();
        $tx1Uuid = (string) Str::uuid7();

        $op2Uuid = (string) Str::uuid7();
        $tx2Uuid = (string) Str::uuid7();

        $op3Uuid = (string) Str::uuid7();
        $tx3Uuid = (string) Str::uuid7();

        $pushBatch = [
            'device_identifier' => 'device-a-pixel',
            'operations' => [
                [
                    'operation_uuid' => $op1Uuid,
                    'entity_type' => 'transaction',
                    'entity_uuid' => $tx1Uuid,
                    'action' => 'upsert',
                    'base_revision' => 0,
                    'payload' => [
                        'type' => 'expense',
                        'visibility' => 'shared',
                        'wallet_id' => $wallet['id'],
                        'category_id' => $expenseCat->id,
                        'amount' => '200000.00',
                        'transaction_date' => '2026-11-22 08:00:00',
                        'description' => 'Sarapan Offline 1',
                    ],
                ],
                [
                    'operation_uuid' => $op2Uuid,
                    'entity_type' => 'transaction',
                    'entity_uuid' => $tx2Uuid,
                    'action' => 'upsert',
                    'base_revision' => 0,
                    'payload' => [
                        'type' => 'expense',
                        'wallet_id' => $wallet['id'],
                        'category_id' => $incomeCat->id, // Invalid category type mismatch!
                        'amount' => '50000.00',
                    ],
                ],
                [
                    'operation_uuid' => $op3Uuid,
                    'entity_type' => 'transaction',
                    'entity_uuid' => $tx3Uuid,
                    'action' => 'upsert',
                    'base_revision' => 0,
                    'payload' => [
                        'type' => 'expense',
                        'visibility' => 'shared',
                        'wallet_id' => $wallet['id'],
                        'category_id' => $expenseCat->id,
                        'amount' => '100000.00',
                        'transaction_date' => '2026-11-22 09:00:00',
                        'description' => 'Bensin Offline 3',
                    ],
                ],
            ],
        ];

        $pushResp = $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/sync/push', $pushBatch);

        $pushResp->assertOk()
            ->assertJsonPath('data.results.0.status', 'applied')
            ->assertJsonPath('data.results.0.server_revision', 1)
            ->assertJsonPath('data.results.1.status', 'rejected')
            ->assertJsonPath('data.results.1.error_code', 'CATEGORY_TYPE_MISMATCH')
            ->assertJsonPath('data.results.2.status', 'applied')
            ->assertJsonPath('data.results.2.server_revision', 1);

        // Wallet balance must reflect only Op 1 (200,000) and Op 3 (100,000) -> 5,000,000 - 300,000 = 4,700,000.00
        $this->assertSame('4700000.00', Wallet::findOrFail($wallet['id'])->cached_balance);

        // 3. Re-sending the exact same push batch (e.g., due to mobile timeout/retry) must be idempotent
        $retryPushResp = $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/sync/push', $pushBatch);

        $retryPushResp->assertOk()
            ->assertJsonPath('data.results.0.status', 'applied')
            ->assertJsonPath('data.results.0.idempotent_replay', true)
            ->assertJsonPath('data.results.2.status', 'applied')
            ->assertJsonPath('data.results.2.idempotent_replay', true);

        // Balance must NOT be deducted again!
        $this->assertSame('4700000.00', Wallet::findOrFail($wallet['id'])->cached_balance);

        // 4. Device B pulls incremental operations from cursor 0
        $pullResp = $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/sync/pull?after_cursor=0&device_identifier=device-b-ipad');

        $pullResp->assertOk()
            ->assertJsonCount(2, 'data.operations')
            ->assertJsonPath('data.operations.0.entity_uuid', $tx1Uuid)
            ->assertJsonPath('data.operations.1.entity_uuid', $tx3Uuid);

        $latestCursor = (int) $pullResp->json('data.next_cursor');
        $this->assertGreaterThan(0, $latestCursor);

        // 5. Device B acknowledges the cursor and checks status
        $this->actingAs($owner, 'sanctum')
            ->postJson('/api/v1/sync/acknowledge', [
                'device_identifier' => 'device-b-ipad',
                'last_acknowledged_cursor' => $latestCursor,
            ])
            ->assertOk()
            ->assertJsonPath('data.last_acknowledged_cursor', $latestCursor);

        $this->actingAs($owner, 'sanctum')
            ->getJson('/api/v1/sync/status?device_identifier=device-b-ipad')
            ->assertOk()
            ->assertJsonPath('data.pending_pull_count', 0)
            ->assertJsonPath('data.is_up_to_date', true);
    }

    public function test_conflict_detection_conflict_recovery_tombstone_deletion_bootstrap_and_privacy_filtering(): void
    {
        $owner = User::factory()->create(['name' => 'Ayah']);
        $member = User::factory()->create(['name' => 'Anak']);

        $famResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/families', [
            'name' => 'Keluarga Konflik Sync',
            'set_as_default' => true,
        ]);
        $familyId = (int) $famResp->json('data.id');

        $inv = $this->actingAs($owner, 'sanctum')->postJson("/api/v1/families/{$familyId}/invitations", [
            'role' => FamilyRoleSlug::MEMBER->value,
        ]);
        $this->actingAs($member, 'sanctum')->postJson('/api/v1/invitations/accept', [
            'invitation_code' => $inv->json('data.invitation_code'),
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

        // 1. Create a transaction at revision = 1 (Amount: 100,000) -> Wallet balance = 1,900,000.00
        $txResp = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'visibility' => 'shared',
            'wallet_id' => $wallet['id'],
            'category_id' => $expenseCat->id,
            'amount' => '100000.00',
            'description' => 'Versi Awal v1',
        ]);
        $txUuid = (string) $txResp->json('data.uuid');

        // 2. Device A updates the transaction online to revision = 2 (Amount: 150,000) -> Wallet balance = 1,850,000.00
        $this->actingAs($owner, 'sanctum')->putJson("/api/v1/transactions/{$txUuid}", [
            'amount' => '150000.00',
            'description' => 'Versi Server v2',
        ])->assertOk()->assertJsonPath('data.revision', 2);

        $this->assertSame('1850000.00', Wallet::findOrFail($wallet['id'])->cached_balance);

        // 3. Device B (which was offline and still on base_revision = 1) pushes a conflicting edit (Amount: 250,000)
        // Server MUST detect the revision conflict (1 < 2), preserve the server version (v2 = 150,000),
        // and return status = 'conflict' with server_record.
        $conflictPush = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/sync/push', [
            'device_identifier' => 'device-b-offline',
            'operations' => [
                [
                    'operation_uuid' => (string) Str::uuid7(),
                    'entity_type' => 'transaction',
                    'entity_uuid' => $txUuid,
                    'action' => 'upsert',
                    'base_revision' => 1,
                    'payload' => [
                        'amount' => '250000.00',
                        'description' => 'Versi Offline Device B',
                    ],
                ],
            ],
        ]);

        $conflictPush->assertOk()
            ->assertJsonPath('data.results.0.status', 'conflict')
            ->assertJsonPath('data.results.0.base_revision', 1)
            ->assertJsonPath('data.results.0.server_revision', 2)
            ->assertJsonPath('data.results.0.server_record.amount', '150000.00');

        // Wallet balance must remain untouched at 1,850,000.00!
        $this->assertSame('1850000.00', Wallet::findOrFail($wallet['id'])->cached_balance);

        // 4. User resolves conflict by choosing "Use Local Device Version" (sends base_revision = 2)
        // Server now applies the change cleanly (reversing 150,000 and recording 250,000 -> Wallet balance = 1,750,000.00, revision = 3)
        $resolvedPush = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/sync/push', [
            'device_identifier' => 'device-b-offline',
            'operations' => [
                [
                    'operation_uuid' => (string) Str::uuid7(),
                    'entity_type' => 'transaction',
                    'entity_uuid' => $txUuid,
                    'action' => 'upsert',
                    'base_revision' => 2,
                    'payload' => [
                        'amount' => '250000.00',
                        'description' => 'Resolusi Konflik Disetujui',
                    ],
                ],
            ],
        ]);

        $resolvedPush->assertOk()
            ->assertJsonPath('data.results.0.status', 'applied')
            ->assertJsonPath('data.results.0.server_revision', 3);

        $this->assertSame('1750000.00', Wallet::findOrFail($wallet['id'])->cached_balance);

        // 5. Push a deletion (tombstone) for the transaction -> Wallet balance returns to 2,000,000.00
        $cursorBeforeDelete = (int) $resolvedPush->json('data.latest_server_cursor');

        $deletePush = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/sync/push', [
            'device_identifier' => 'device-b-offline',
            'operations' => [
                [
                    'operation_uuid' => (string) Str::uuid7(),
                    'entity_type' => 'transaction',
                    'entity_uuid' => $txUuid,
                    'action' => 'delete',
                    'base_revision' => 3,
                ],
            ],
        ]);

        $deletePush->assertOk()
            ->assertJsonPath('data.results.0.status', 'applied');

        $this->assertSame('2000000.00', Wallet::findOrFail($wallet['id'])->cached_balance);

        // Pulling after cursorBeforeDelete returns the tombstone operation (action = 'delete')
        $tombstonePull = $this->actingAs($owner, 'sanctum')
            ->getJson("/api/v1/sync/pull?after_cursor={$cursorBeforeDelete}");

        $tombstonePull->assertOk()
            ->assertJsonCount(1, 'data.operations')
            ->assertJsonPath('data.operations.0.entity_uuid', $txUuid)
            ->assertJsonPath('data.operations.0.action', 'delete');

        // 6. Owner creates a PRIVATE transaction -> Member pulling `/sync/pull` or `/sync/bootstrap` MUST NOT receive it!
        $privateTx = $this->actingAs($owner, 'sanctum')->postJson('/api/v1/transactions', [
            'type' => 'expense',
            'visibility' => 'private',
            'wallet_id' => $wallet['id'],
            'category_id' => $expenseCat->id,
            'amount' => '99000.00',
            'description' => 'Rahasia Ayah',
        ])->json('data');

        $memberPull = $this->actingAs($member, 'sanctum')
            ->getJson('/api/v1/sync/pull?after_cursor=0');
        $pulledUuids = collect($memberPull->json('data.operations'))->pluck('entity_uuid')->all();
        $this->assertNotContains($privateTx['uuid'], $pulledUuids);

        $memberBootstrap = $this->actingAs($member, 'sanctum')
            ->getJson('/api/v1/sync/bootstrap');
        $memberBootstrap->assertOk();
        $bootstrapTxUuids = collect($memberBootstrap->json('data.transactions'))->pluck('uuid')->all();
        $this->assertNotContains($privateTx['uuid'], $bootstrapTxUuids);
    }
}
