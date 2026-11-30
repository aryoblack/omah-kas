# family_finance

## Android distribution builds

Two Android flavors are available:

- Online: `flutter build apk --release --flavor online --dart-define=API_BASE_URL=https://your-host/api/v1/`
- Offline: `flutter build apk --release --flavor offline`

After building, copy the APKs into the tracked deploy folder before pushing to `main` (the GitHub Actions deploy workflow uploads this folder; it does not build the APKs):

```powershell
Copy-Item build/app/outputs/flutter-apk/app-online-release.apk ../deploy/downloads/family-finance-latest.apk -Force
Copy-Item build/app/outputs/flutter-apk/app-offline-release.apk ../deploy/downloads/family-finance-offline-latest.apk -Force
```

The offline flavor stores its profile, wallets, categories, and transactions on the device. It disables API requests and automatic sync; update checks use the published GitHub version manifest. Add `offline_apk_url` under `android` in `deploy/app-version.json` and publish a matching offline APK before enabling installation updates for offline users.

To configure developer support, pass `--dart-define=DONATION_INFO="https://your-donation-link"` when building either flavor. Feedback currently opens the project's GitHub Issues page.

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
