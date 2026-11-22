<?php

declare(strict_types=1);

namespace Database\Seeders;

use App\Enums\CategoryType;
use App\Models\Category;
use Illuminate\Database\Seeder;

class DefaultCategorySeeder extends Seeder
{
    public function run(): void
    {
        $incomeCategories = [
            ['name' => 'Gaji & Upah', 'icon' => 'payments', 'color' => '#16A34A', 'sort_order' => 1],
            ['name' => 'Bonus & THR', 'icon' => 'redeem', 'color' => '#10B981', 'sort_order' => 2],
            ['name' => 'Hasil Usaha & Bisnis', 'icon' => 'storefront', 'color' => '#0D9488', 'sort_order' => 3],
            ['name' => 'Investasi & Dividen', 'icon' => 'trending_up', 'color' => '#0284C7', 'sort_order' => 4],
            ['name' => 'Hadiah & Pemberian', 'icon' => 'card_giftcard', 'color' => '#8B5CF6', 'sort_order' => 5],
            ['name' => 'Pemasukan Lainnya', 'icon' => 'account_balance_wallet', 'color' => '#64748B', 'sort_order' => 6],
        ];

        $expenseCategories = [
            ['name' => 'Makanan & Kebutuhan Dapur', 'icon' => 'restaurant', 'color' => '#DC2626', 'sort_order' => 1],
            ['name' => 'Rumah & Tagihan Utilitas', 'icon' => 'home', 'color' => '#EA580C', 'sort_order' => 2],
            ['name' => 'Transportasi & BBM', 'icon' => 'directions_car', 'color' => '#D97706', 'sort_order' => 3],
            ['name' => 'Pendidikan Anak', 'icon' => 'school', 'color' => '#2563EB', 'sort_order' => 4],
            ['name' => 'Kesehatan & Medis', 'icon' => 'medical_services', 'color' => '#E11D48', 'sort_order' => 5],
            ['name' => 'Belanja Rumah Tangga', 'icon' => 'shopping_bag', 'color' => '#7C3AED', 'sort_order' => 6],
            ['name' => 'Komunikasi & Internet', 'icon' => 'wifi', 'color' => '#0891B2', 'sort_order' => 7],
            ['name' => 'Hiburan & Rekreasi', 'icon' => 'movie', 'color' => '#DB2777', 'sort_order' => 8],
            ['name' => 'Zakat, Amal & Sosial', 'icon' => 'volunteer_activism', 'color' => '#16A34A', 'sort_order' => 9],
            ['name' => 'Asuransi & Pajak', 'icon' => 'verified_user', 'color' => '#4F46E5', 'sort_order' => 10],
            ['name' => 'Pengeluaran Lainnya', 'icon' => 'more_horiz', 'color' => '#64748B', 'sort_order' => 11],
        ];

        foreach ($incomeCategories as $category) {
            Category::query()->updateOrCreate(
                [
                    'family_id' => null,
                    'type' => CategoryType::INCOME->value,
                    'name' => $category['name'],
                ],
                [
                    'icon' => $category['icon'],
                    'color' => $category['color'],
                    'is_system' => true,
                    'sort_order' => $category['sort_order'],
                ]
            );
        }

        foreach ($expenseCategories as $category) {
            Category::query()->updateOrCreate(
                [
                    'family_id' => null,
                    'type' => CategoryType::EXPENSE->value,
                    'name' => $category['name'],
                ],
                [
                    'icon' => $category['icon'],
                    'color' => $category['color'],
                    'is_system' => true,
                    'sort_order' => $category['sort_order'],
                ]
            );
        }
    }
}
