<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('notifications', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->nullable()->constrained('families')->restrictOnDelete();
            $table->foreignId('user_id')->constrained('users')->restrictOnDelete();
            $table->string('type', 100);
            $table->string('title', 191);
            $table->text('body');
            $table->json('data_json')->nullable();
            $table->timestamp('read_at')->nullable();
            $table->timestamps();

            $table->index(['user_id', 'read_at', 'created_at'], 'idx_notifications_user_read');
            $table->index(['family_id', 'created_at'], 'idx_notifications_family');
        });

        Schema::create('activity_logs', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->nullable()->constrained('families')->restrictOnDelete();
            $table->foreignId('user_id')->nullable()->constrained('users')->restrictOnDelete();
            $table->foreignId('device_id')->nullable()->constrained('devices')->restrictOnDelete();
            $table->string('action', 100);
            $table->string('auditable_type', 100);
            $table->unsignedBigInteger('auditable_id')->nullable();
            $table->uuid('auditable_uuid')->nullable();
            $table->json('old_values_json')->nullable();
            $table->json('new_values_json')->nullable();
            $table->string('ip_address', 45)->nullable();
            $table->string('user_agent', 255)->nullable();
            $table->timestamp('created_at')->useCurrent();

            $table->index(['family_id', 'created_at'], 'idx_activity_logs_family_date');
            $table->index(['auditable_type', 'auditable_id'], 'idx_activity_logs_auditable');
        });

        Schema::create('sync_operations', function (Blueprint $table): void {
            $table->id();
            $table->uuid('operation_uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('user_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('device_id')->nullable()->constrained('devices')->restrictOnDelete();
            $table->string('entity_type', 64);
            $table->uuid('entity_uuid');
            $table->string('visibility', 32)->default('shared');
            $table->foreignId('owner_user_id')->nullable()->constrained('users')->restrictOnDelete();
            $table->string('action', 16);
            $table->unsignedBigInteger('entity_revision')->default(1);
            $table->json('payload');
            $table->timestamp('created_at')->useCurrent();

            $table->index(['family_id', 'id'], 'idx_sync_ops_family_cursor');
            $table->index(['family_id', 'entity_type', 'entity_uuid'], 'idx_sync_ops_entity');
        });

        Schema::create('sync_cursors', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('user_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('device_id')->constrained('devices')->restrictOnDelete();
            $table->unsignedBigInteger('last_acknowledged_cursor')->default(0);
            $table->timestamp('last_pushed_at')->nullable();
            $table->timestamp('last_pulled_at')->nullable();
            $table->timestamps();

            $table->unique(['family_id', 'device_id'], 'uk_sync_cursors_family_device');
        });

        Schema::create('idempotency_keys', function (Blueprint $table): void {
            $table->id();
            $table->char('key_hash', 64)->unique();
            $table->foreignId('family_id')->nullable()->constrained('families')->restrictOnDelete();
            $table->foreignId('user_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('device_id')->nullable()->constrained('devices')->restrictOnDelete();
            $table->string('endpoint', 191);
            $table->char('request_hash', 64);
            $table->unsignedSmallInteger('response_code');
            $table->json('response_body');
            $table->timestamp('expires_at');
            $table->timestamp('created_at')->useCurrent();

            $table->index('expires_at', 'idx_idempotency_keys_expires');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('idempotency_keys');
        Schema::dropIfExists('sync_cursors');
        Schema::dropIfExists('sync_operations');
        Schema::dropIfExists('activity_logs');
        Schema::dropIfExists('notifications');
    }
};
