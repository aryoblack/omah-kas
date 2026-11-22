<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('wallets', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->string('name', 150);
            $table->string('type', 32)->default('cash');
            $table->char('currency_code', 3)->default('IDR');
            $table->string('account_number', 64)->nullable();
            $table->string('institution_name', 128)->nullable();
            $table->decimal('initial_balance', 18, 2)->default(0);
            $table->decimal('cached_balance', 18, 2)->default(0);
            $table->string('color', 16)->nullable();
            $table->string('icon', 64)->nullable();
            $table->boolean('is_excluded_from_total')->default(false);
            $table->boolean('is_archived')->default(false);
            $table->unsignedBigInteger('revision')->default(1);
            $table->timestamps();
            $table->softDeletes();

            $table->index(['family_id', 'is_archived'], 'idx_wallets_family_archived');
            $table->index(['family_id', 'type'], 'idx_wallets_family_type');
        });

        Schema::create('categories', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->nullable()->constrained('families')->restrictOnDelete();
            $table->foreignId('parent_id')->nullable()->constrained('categories')->restrictOnDelete();
            $table->string('name', 120);
            $table->string('type', 32);
            $table->string('icon', 64)->nullable();
            $table->string('color', 16)->nullable();
            $table->boolean('is_system')->default(false);
            $table->integer('sort_order')->default(0);
            $table->unsignedBigInteger('revision')->default(1);
            $table->timestamps();
            $table->softDeletes();

            $table->index(['family_id', 'type', 'sort_order'], 'idx_categories_family_type_order');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('categories');
        Schema::dropIfExists('wallets');
    }
};
