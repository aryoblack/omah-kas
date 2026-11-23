<?php

declare(strict_types=1);

return [
    'android' => [
        'latest_version' => env('APP_ANDROID_LATEST_VERSION', '1.0.8'),
        'latest_build_number' => (int) env('APP_ANDROID_LATEST_BUILD', 9),
        'min_supported_build_number' => (int) env('APP_ANDROID_MIN_BUILD', 1),
        'apk_url' => env('APP_ANDROID_APK_URL', 'https://finance.aryocoding.com/downloads/family-finance-latest.apk'),
        'release_notes' => env(
            'APP_ANDROID_RELEASE_NOTES',
            'OmahKas v1.0.8: Progres Anggaran Bulanan kini konsisten dengan kategori dianggarkan, info terpisah untuk pengeluaran di luar anggaran, progress bar & tombol hapus per kategori anggaran.'
        ),
    ],
];
