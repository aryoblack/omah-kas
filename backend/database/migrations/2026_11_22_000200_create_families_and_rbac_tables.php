<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('families', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->string('name', 150);
            $table->text('description')->nullable();
            $table->char('currency_code', 3)->default('IDR');
            $table->string('timezone', 64)->default('Asia/Jakarta');
            $table->foreignId('owner_user_id')->constrained('users')->restrictOnDelete();
            $table->timestamps();
            $table->softDeletes();

            $table->index('owner_user_id', 'idx_families_owner');
        });

        Schema::create('family_roles', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->nullable()->constrained('families')->restrictOnDelete();
            $table->string('slug', 64);
            $table->string('name', 100);
            $table->string('description', 255)->nullable();
            $table->boolean('is_system')->default(false);
            $table->timestamps();

            $table->index(['family_id', 'slug'], 'idx_family_roles_family_slug');
        });

        Schema::create('family_permissions', function (Blueprint $table): void {
            $table->id();
            $table->string('slug', 100)->unique();
            $table->string('name', 150);
            $table->string('module', 64);
            $table->string('description', 255)->nullable();
            $table->timestamps();

            $table->index('module', 'idx_family_permissions_module');
        });

        Schema::create('family_role_permissions', function (Blueprint $table): void {
            $table->id();
            $table->foreignId('family_role_id')->constrained('family_roles')->restrictOnDelete();
            $table->foreignId('family_permission_id')->constrained('family_permissions')->restrictOnDelete();
            $table->timestamps();

            $table->unique(['family_role_id', 'family_permission_id'], 'uk_family_role_permission');
        });

        Schema::create('family_members', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('user_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('family_role_id')->constrained('family_roles')->restrictOnDelete();
            $table->string('role_slug', 64)->default('member');
            $table->json('custom_permissions_json')->nullable();
            $table->string('status', 32)->default('active');
            $table->timestamp('joined_at')->nullable();
            $table->timestamp('removed_at')->nullable();
            $table->timestamps();
            $table->softDeletes();

            $table->unique(['family_id', 'user_id'], 'uk_family_members_family_user');
            $table->index(['user_id', 'status'], 'idx_family_members_user_status');
            $table->index(['family_id', 'status', 'role_slug'], 'idx_family_members_family_role');
        });

        Schema::create('family_invitations', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('invited_by_user_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('family_role_id')->constrained('family_roles')->restrictOnDelete();
            $table->string('email')->nullable();
            $table->char('invitation_code_hash', 64)->unique();
            $table->string('code_prefix', 12);
            $table->string('status', 32)->default('pending');
            $table->timestamp('expires_at');
            $table->foreignId('accepted_by_user_id')->nullable()->constrained('users')->restrictOnDelete();
            $table->timestamp('accepted_at')->nullable();
            $table->timestamps();

            $table->index(['family_id', 'status', 'expires_at'], 'idx_invitations_family_status');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('family_invitations');
        Schema::dropIfExists('family_members');
        Schema::dropIfExists('family_role_permissions');
        Schema::dropIfExists('family_permissions');
        Schema::dropIfExists('family_roles');
        Schema::dropIfExists('families');
    }
};
