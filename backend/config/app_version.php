<?php

declare(strict_types=1);

return [
    'android' => [
        'latest_version' => env('APP_ANDROID_LATEST_VERSION', '1.0.7'),
        'latest_build_number' => (int) env('APP_ANDROID_LATEST_BUILD', 8),
        'min_supported_build_number' => (int) env('APP_ANDROID_MIN_BUILD', 1),
        'apk_url' => env('APP_ANDROID_APK_URL', 'https://finance.aryocoding.com/downloads/family-finance-latest.apk'),
        'release_notes' => env(
            'APP_ANDROID_RELEASE_NOTES',
            'OmahKas v1.0.7: Standardisasi format Rupiah (Rp) di seluruh modul termasuk Riwayat Edit/Hapus serta Export Laporan PDF & Excel.'
        ),
    ],
];
