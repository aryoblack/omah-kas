<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('transactions', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('wallet_id')->constrained('wallets')->restrictOnDelete();
            $table->foreignId('destination_wallet_id')->nullable()->constrained('wallets')->restrictOnDelete();
            $table->foreignId('category_id')->nullable()->constrained('categories')->restrictOnDelete();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('owner_user_id')->constrained('users')->restrictOnDelete();
            $table->string('type', 32);
            $table->string('visibility', 32)->default('shared');
            $table->decimal('amount', 18, 2);
            $table->dateTime('transaction_date');
            $table->string('description', 255)->nullable();
            $table->text('notes')->nullable();
            $table->string('reference_number', 100)->nullable();
            $table->unsignedBigInteger('revision')->default(1);
            $table->timestamps();
            $table->softDeletes();

            $table->index(['family_id', 'transaction_date'], 'idx_tx_family_date');
            $table->index(['family_id', 'wallet_id', 'transaction_date'], 'idx_tx_family_wallet');
            $table->index(['family_id', 'destination_wallet_id', 'transaction_date'], 'idx_tx_family_dest_wallet');
            $table->index(['family_id', 'category_id', 'transaction_date'], 'idx_tx_family_category');
            $table->index(['family_id', 'visibility', 'owner_user_id'], 'idx_tx_family_visibility');
            $table->index(['family_id', 'type', 'transaction_date'], 'idx_tx_family_type_date');
        });

        Schema::create('wallet_entries', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('wallet_id')->constrained('wallets')->restrictOnDelete();
            $table->foreignId('transaction_id')->nullable()->constrained('transactions')->restrictOnDelete();
            $table->foreignId('reversed_entry_id')->nullable()->constrained('wallet_entries')->restrictOnDelete();
            $table->foreignId('created_by_user_id')->constrained('users')->restrictOnDelete();
            $table->string('entry_type', 32);
            $table->string('direction', 16);
            $table->decimal('amount', 18, 2);
            $table->decimal('balance_before', 18, 2);
            $table->decimal('balance_after', 18, 2);
            $table->dateTime('occurred_at');
            $table->string('description', 255)->nullable();
            $table->timestamp('created_at')->useCurrent();

            $table->index(['family_id', 'wallet_id', 'occurred_at', 'id'], 'idx_ledger_wallet_date');
            $table->index(['transaction_id'], 'idx_ledger_transaction');
        });

        Schema::create('transaction_attachments', function (Blueprint $table): void {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->foreignId('family_id')->constrained('families')->restrictOnDelete();
            $table->foreignId('transaction_id')->constrained('transactions')->restrictOnDelete();
            $table->foreignId('uploaded_by_user_id')->constrained('users')->restrictOnDelete();
            $table->string('disk', 32)->default('private');
            $table->string('file_path', 255);
            $table->string('original_name', 255);
            $table->string('mime_type', 100);
            $table->unsignedBigInteger('file_size');
            $table->char('checksum_sha256', 64)->nullable();
            $table->unsignedBigInteger('revision')->default(1);
            $table->timestamps();
            $table->softDeletes();

            $table->index(['family_id', 'transaction_id'], 'idx_attachments_family_tx');
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('transaction_attachments');
        Schema::dropIfExists('wallet_entries');
        Schema::dropIfExists('transactions');
    }
};
