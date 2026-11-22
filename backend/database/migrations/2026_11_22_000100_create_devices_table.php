<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('devices', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('user_id')->constrained('users')->restrictOnDelete();
            $table->string('device_identifier', 128);
            $table->string('device_name', 128);
            $table->string('platform', 32)->default('android');
            $table->string('os_version', 64)->nullable();
            $table->string('app_version', 32)->nullable();
            $table->string('fcm_token', 255)->nullable();
            $table->timestamp('last_active_at')->nullable();
            $table->timestamp('revoked_at')->nullable();
            $table->timestamps();

            $table->unique(['user_id', 'device_identifier'], 'uk_devices_user_identifier');
            $table->index(['user_id', 'revoked_at'], 'idx_devices_user_revoked');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('devices');
    }
};
