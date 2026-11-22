<?php

declare(strict_types=1);

namespace Database\Seeders;

use App\Enums\FamilyRoleSlug;
use App\Models\FamilyPermission;
use App\Models\FamilyRole;
use Illuminate\Database\Seeder;

class FamilyRolePermissionSeeder extends Seeder
{
    public function run(): void
    {
        $permissions = [
            ['slug' => 'family.view', 'name' => 'Lihat Profil Keluarga', 'module' => 'family'],
            ['slug' => 'family.manage', 'name' => 'Kelola Pengaturan Keluarga', 'module' => 'family'],
            ['slug' => 'member.view', 'name' => 'Lihat Anggota Keluarga', 'module' => 'members'],
            ['slug' => 'member.manage', 'name' => 'Kelola Anggota & Undangan', 'module' => 'members'],
            ['slug' => 'wallet.view', 'name' => 'Lihat Rekening & Dompet', 'module' => 'wallets'],
            ['slug' => 'wallet.manage', 'name' => 'Kelola Rekening & Dompet', 'module' => 'wallets'],
            ['slug' => 'category.view', 'name' => 'Lihat Kategori', 'module' => 'categories'],
            ['slug' => 'category.manage', 'name' => 'Kelola Kategori', 'module' => 'categories'],
            ['slug' => 'transaction.view_shared', 'name' => 'Lihat Transaksi Bersama', 'module' => 'transactions'],
            ['slug' => 'transaction.view_private', 'name' => 'Lihat Transaksi Pribadi Anggota Lain', 'module' => 'transactions'],
            ['slug' => 'transaction.create', 'name' => 'Buat Transaksi', 'module' => 'transactions'],
            ['slug' => 'transaction.update_own', 'name' => 'Ubah Transaksi Milik Sendiri', 'module' => 'transactions'],
            ['slug' => 'transaction.update_any', 'name' => 'Ubah Seluruh Transaksi Bersama', 'module' => 'transactions'],
            ['slug' => 'transaction.delete_own', 'name' => 'Hapus Transaksi Milik Sendiri', 'module' => 'transactions'],
            ['slug' => 'transaction.delete_any', 'name' => 'Hapus Seluruh Transaksi Bersama', 'module' => 'transactions'],
            ['slug' => 'budget.view', 'name' => 'Lihat Anggaran', 'module' => 'budgets'],
            ['slug' => 'budget.manage', 'name' => 'Kelola Anggaran', 'module' => 'budgets'],
            ['slug' => 'savings.view', 'name' => 'Lihat Target Tabungan', 'module' => 'savings'],
            ['slug' => 'savings.manage', 'name' => 'Kelola Target Tabungan', 'module' => 'savings'],
            ['slug' => 'debt.view', 'name' => 'Lihat Utang & Piutang', 'module' => 'debts'],
            ['slug' => 'debt.manage', 'name' => 'Kelola Utang & Piutang', 'module' => 'debts'],
            ['slug' => 'bill.view', 'name' => 'Lihat Tagihan & Transaksi Berulang', 'module' => 'bills'],
            ['slug' => 'bill.manage', 'name' => 'Kelola Tagihan & Transaksi Berulang', 'module' => 'bills'],
            ['slug' => 'report.view', 'name' => 'Lihat Dashboard & Laporan Keuangan', 'module' => 'reports'],
            ['slug' => 'report.export', 'name' => 'Ekspor Laporan PDF & Excel', 'module' => 'reports'],
        ];

        $permissionIdBySlug = [];
        foreach ($permissions as $item) {
            $permission = FamilyPermission::query()->updateOrCreate(
                ['slug' => $item['slug']],
                [
                    'name' => $item['name'],
                    'module' => $item['module'],
                    'description' => $item['name'],
                ]
            );
            $permissionIdBySlug[$permission->slug] = $permission->id;
        }

        $roleDefinitions = [
            FamilyRoleSlug::OWNER->value => [
                'name' => 'Pemilik Keluarga (Owner)',
                'description' => 'Administrasi penuh keluarga dan seluruh fitur keuangan.',
                'permissions' => array_keys($permissionIdBySlug),
            ],
            FamilyRoleSlug::ADMIN->value => [
                'name' => 'Pengelola Keluarga (Admin)',
                'description' => 'Mengelola operasional keuangan keluarga, anggaran, dan anggota.',
                'permissions' => array_values(array_diff(
                    array_keys($permissionIdBySlug),
                    ['transaction.view_private']
                )),
            ],
            FamilyRoleSlug::MEMBER->value => [
                'name' => 'Anggota Keluarga (Member)',
                'description' => 'Mencatat transaksi, mengelola transaksi sendiri, dan melihat keuangan bersama.',
                'permissions' => [
                    'family.view',
                    'member.view',
                    'wallet.view',
                    'category.view',
                    'transaction.view_shared',
                    'transaction.create',
                    'transaction.update_own',
                    'transaction.delete_own',
                    'budget.view',
                    'savings.view',
                    'debt.view',
                    'bill.view',
                    'report.view',
                ],
            ],
            FamilyRoleSlug::VIEWER->value => [
                'name' => 'Pengamat (Viewer)',
                'description' => 'Akses baca (read-only) terhadap keuangan bersama dan laporan yang diizinkan.',
                'permissions' => [
                    'family.view',
                    'member.view',
                    'wallet.view',
                    'category.view',
                    'transaction.view_shared',
                    'budget.view',
                    'savings.view',
                    'debt.view',
                    'bill.view',
                    'report.view',
                ],
            ],
        ];

        foreach ($roleDefinitions as $slug => $definition) {
            $role = FamilyRole::query()->updateOrCreate(
                [
                    'family_id' => null,
                    'slug' => $slug,
                ],
                [
                    'name' => $definition['name'],
                    'description' => $definition['description'],
                    'is_system' => true,
                ]
            );

            $permissionIds = array_map(
                fn (string $permSlug): int => $permissionIdBySlug[$permSlug],
                $definition['permissions']
            );

            $role->permissions()->sync($permissionIds);
        }
    }
}
