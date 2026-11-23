<?php

declare(strict_types=1);

return [
    'android' => [
        'latest_version' => env('APP_ANDROID_LATEST_VERSION', '1.1.0'),
        'latest_build_number' => (int) env('APP_ANDROID_LATEST_BUILD', 11),
        'min_supported_build_number' => (int) env('APP_ANDROID_MIN_BUILD', 1),
        'apk_url' => env('APP_ANDROID_APK_URL', 'https://finance.aryocoding.com/downloads/family-finance-latest.apk'),
        'release_notes' => env(
            'APP_ANDROID_RELEASE_NOTES',
            'OmahKas v1.1.0: Redesign Neo-Bank Fintech — Kartu Saldo & Rekening bergaya kartu bank, Quick Actions 4-kolom, Panel Transaksi Terbaru terpadu, dan Floating Pill Bottom Navigation.'
        ),
    ],
];
