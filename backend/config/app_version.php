<?php

declare(strict_types=1);

return [
    'android' => [
        'latest_version' => env('APP_ANDROID_LATEST_VERSION', '1.0.5'),
        'latest_build_number' => (int) env('APP_ANDROID_LATEST_BUILD', 6),
        'min_supported_build_number' => (int) env('APP_ANDROID_MIN_BUILD', 1),
        'apk_url' => env('APP_ANDROID_APK_URL', 'https://finance.aryocoding.com/downloads/family-finance-latest.apk'),
        'release_notes' => env(
            'APP_ANDROID_RELEASE_NOTES',
            'OmahKas v1.0.5: Perbaikan penuh CRUD Anggaran Bulanan (+ Edit & Realisasi), Edit/Hapus Transaksi Rutin, perbaikan Ubah Peran Anggota, serta penanganan error & loading di seluruh form.'
        ),
    ],
];
