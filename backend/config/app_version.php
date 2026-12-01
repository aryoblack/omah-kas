<?php

declare(strict_types=1);

return [
    'android' => [
        'latest_version' => env('APP_ANDROID_LATEST_VERSION', '1.1.2'),
        'latest_build_number' => (int) env('APP_ANDROID_LATEST_BUILD', 13),
        'min_supported_build_number' => (int) env('APP_ANDROID_MIN_BUILD', 1),
        'apk_url' => env('APP_ANDROID_APK_URL', 'https://finance.aryocoding.com/downloads/family-finance-latest.apk'),
        'offline_apk_url' => env('APP_ANDROID_OFFLINE_APK_URL', 'https://finance.aryocoding.com/downloads/family-finance-offline-latest.apk'),
        'release_notes' => env(
            'APP_ANDROID_RELEASE_NOTES',
            'OmahKas v1.1.2: Perbaikan layout kartu yang terhimpit pada tab Rutin, Utang & Piutang, Tagihan, serta kartu Pembaruan Aplikasi.'
        ),
    ],
];
