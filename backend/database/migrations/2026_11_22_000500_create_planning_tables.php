<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('budgets', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->string('name', 150);
            $table->unsignedSmallInteger('period_year');
            $table->unsignedTinyInteger('period_month');
            $table->decimal('total_amount', 18, 2)->default(0);
            $table->text('notes')->nullable();
            $table->unsignedBigInteger('revision')->default(1);
            $table->timestamps();
            $table->softDeletes();

            $table->unique(['family_id', 'period_year', 'period_month'], 'uk_budgets_family_period');
        });

        Schema::create('budget_details', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('budget_id')->constrained('budgets')->restrictOnDelete();
            $table->foreignId('category_id')->constrained('categories')->restrictOnDelete();
            $table->decimal('amount', 18, 2);
            $table->unsignedTinyInteger('alert_threshold_percent')->default(80);
            $table->unsignedBigInteger('revision')->default(1);
            $table->timestamps();
            $table->softDeletes();

            $table->unique(['budget_id', 'category_id'], 'uk_budget_details_category');
            $table->index(['family_id', 'category_id'], 'idx_budget_details_family_cat');
        });

        Schema::create('savings_goals', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('linked_wallet_id')->nullable()->constrained('wallets')->restrictOnDelete();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->string('name', 150);
            $table->decimal('target_amount', 18, 2);
            $table->decimal('current_amount', 18, 2)->default(0);
            $table->date('target_date')->nullable();
            $table->string('color', 16)->nullable();
            $table->string('icon', 64)->nullable();
            $table->string('status', 32)->default('active');
            $table->unsignedBigInteger('revision')->default(1);
            $table->timestamps();
            $table->softDeletes();

            $table->index(['family_id', 'status'], 'idx_savings_goals_family_status');
        });

        Schema::create('savings_entries', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('savings_goal_id')->constrained('savings_goals')->restrictOnDelete();
            $table->foreignId('wallet_id')->nullable()->constrained('wallets')->restrictOnDelete();
            $table->foreignId('transaction_id')->nullable()->constrained('transactions')->restrictOnDelete();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->string('direction', 16);
            $table->decimal('amount', 18, 2);
            $table->dateTime('entry_date');
            $table->string('notes', 255)->nullable();
            $table->unsignedBigInteger('revision')->default(1);
            $table->timestamps();
            $table->softDeletes();

            $table->index(['family_id', 'savings_goal_id', 'entry_date'], 'idx_savings_entries_goal_date');
        });

        Schema::create('debts', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->string('type', 32);
            $table->string('counterparty_name', 150);
            $table->string('counterparty_contact', 100)->nullable();
            $table->decimal('principal_amount', 18, 2);
            $table->decimal('remaining_amount', 18, 2);
            $table->date('start_date');
            $table->date('due_date')->nullable();
            $table->string('status', 32)->default('active');
            $table->text('notes')->nullable();
            $table->unsignedBigInteger('revision')->default(1);
            $table->timestamps();
            $table->softDeletes();

            $table->index(['family_id', 'type', 'status'], 'idx_debts_family_type_status');
        });

        Schema::create('debt_payments', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('debt_id')->constrained('debts')->restrictOnDelete();
            $table->foreignId('wallet_id')->nullable()->constrained('wallets')->restrictOnDelete();
            $table->foreignId('transaction_id')->nullable()->constrained('transactions')->restrictOnDelete();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->decimal('amount', 18, 2);
            $table->dateTime('payment_date');
            $table->string('notes', 255)->nullable();
            $table->unsignedBigInteger('revision')->default(1);
            $table->timestamps();
            $table->softDeletes();

            $table->index(['family_id', 'debt_id', 'payment_date'], 'idx_debt_payments_debt_date');
        });

        Schema::create('bills', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('category_id')->constrained('categories')->restrictOnDelete();
            $table->foreignId('default_wallet_id')->nullable()->constrained('wallets')->restrictOnDelete();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->string('name', 150);
            $table->decimal('amount', 18, 2);
            $table->unsignedTinyInteger('due_day')->default(1);
            $table->string('frequency', 32)->default('monthly');
            $table->date('next_due_date');
            $table->unsignedTinyInteger('remind_days_before')->default(3);
            $table->boolean('is_active')->default(true);
            $table->unsignedBigInteger('revision')->default(1);
            $table->timestamps();
            $table->softDeletes();

            $table->index(['family_id', 'is_active', 'next_due_date'], 'idx_bills_family_due');
        });

        Schema::create('recurring_transactions', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('wallet_id')->constrained('wallets')->restrictOnDelete();
            $table->foreignId('destination_wallet_id')->nullable()->constrained('wallets')->restrictOnDelete();
            $table->foreignId('category_id')->nullable()->constrained('categories')->restrictOnDelete();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->string('type', 32);
            $table->string('visibility', 32)->default('shared');
            $table->decimal('amount', 18, 2);
            $table->string('frequency', 32)->default('monthly');
            $table->date('next_run_date');
            $table->dateTime('last_run_at')->nullable();
            $table->string('description', 255)->nullable();
            $table->boolean('is_active')->default(true);
            $table->unsignedBigInteger('revision')->default(1);
            $table->timestamps();
            $table->softDeletes();

            $table->index(['family_id', 'is_active', 'next_run_date'], 'idx_recurring_family_next_run');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('recurring_transactions');
        Schema::dropIfExists('bills');
        Schema::dropIfExists('debt_payments');
        Schema::dropIfExists('debts');
        Schema::dropIfExists('savings_entries');
        Schema::dropIfExists('savings_goals');
        Schema::dropIfExists('budget_details');
        Schema::dropIfExists('budgets');
    }
};
