<?php

declare(strict_types=1);

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('wallets', function (Blueprint $table): void {
            $table->foreignId('owner_user_id')
                ->nullable()
                ->after('created_by_user_id')
                ->constrained('users')
                ->restrictOnDelete();
            $table->string('visibility', 32)
                ->default('shared')
                ->after('type');

            $table->index(['family_id', 'visibility', 'owner_user_id'], 'idx_wallets_family_visibility');
        });
    }

    public function down(): void
    {
        Schema::table('wallets', function (Blueprint $table): void {
            $table->dropIndex('idx_wallets_family_visibility');
            $table->dropConstrainedForeignId('owner_user_id');
            $table->dropColumn('visibility');
        });
    }
};
