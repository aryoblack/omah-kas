import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../network/api_client.dart';

class AppVersionInfo {
  final String currentVersion;
  final int currentBuildNumber;
  final String latestVersion;
  final int latestBuildNumber;
  final int minSupportedBuildNumber;
  final String apkUrl;
  final String? offlineApkUrl;
  final String releaseNotes;

  const AppVersionInfo({
    required this.currentVersion,
    required this.currentBuildNumber,
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.minSupportedBuildNumber,
    required this.apkUrl,
    this.offlineApkUrl,
    required this.releaseNotes,
  });

  bool get hasUpdate =>
      latestBuildNumber > currentBuildNumber && apkUrl.isNotEmpty;

  bool get isForceUpdate =>
      hasUpdate && currentBuildNumber < minSupportedBuildNumber;
}

class AppUpdateService {
  static const MethodChannel _channel =
      MethodChannel('id.familyfinance.family_finance/updater');
  static const String _hostedManifestUrl =
      'https://finance.aryocoding.com/app-version.json';
  static const String _githubManifestUrl =
      'https://raw.githubusercontent.com/aryoblack/omah-kas/main/deploy/app-version.json';
  static const String _githubOnlineApkUrl =
      'https://github.com/aryoblack/omah-kas/raw/main/deploy/downloads/family-finance-latest.apk';
  static const String _githubOfflineApkUrl =
      'https://github.com/aryoblack/omah-kas/raw/main/deploy/downloads/family-finance-offline-latest.apk';

  final ApiClient apiClient;
  final Dio downloadDio;
  final bool offlineBuild;

  AppUpdateService({
    required this.apiClient,
    Dio? downloadDio,
    this.offlineBuild = false,
  }) : downloadDio = downloadDio ?? Dio();

  bool get isAndroidSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<(String, int)> getInstalledVersion() async {
    if (!isAndroidSupported) {
      return ('1.0.1', 2);
    }
    try {
      final localInfo =
          await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
      final currentVersion =
          (localInfo?['versionName'] as String?) ?? '1.0.0';
      final currentBuildNumber =
          (localInfo?['buildNumber'] as num?)?.toInt() ?? 1;
      return (currentVersion, currentBuildNumber);
    } catch (_) {
      return ('1.0.0', 1);
    }
  }

  Future<Map<String, dynamic>?> _fetchAndroidManifest() async {
    if (!offlineBuild) {
      try {
        final response = await apiClient.get('/app-version');
        final data = response['data'] as Map<String, dynamic>?;
        final android = data?['android'] as Map<String, dynamic>?;
        if (android != null) {
          return android;
        }
      } catch (_) {
        // Fallback below if hosting WAF/endpoint blocks request
      }
    }

    for (final manifestUrl in [_hostedManifestUrl, _githubManifestUrl]) {
      try {
        final resp = await downloadDio.get<dynamic>(
          manifestUrl,
          options: Options(responseType: ResponseType.plain),
        );
        final raw = resp.data;
        final decoded = raw is String
            ? jsonDecode(raw) as Map<String, dynamic>
            : raw as Map<String, dynamic>;
        final android = decoded['android'] as Map<String, dynamic>?;
        if (android != null) {
          return android;
        }
      } catch (_) {
        // Coba sumber manifest berikutnya.
      }
    }
    return null;
  }

  Future<AppVersionInfo?> checkForUpdate() async {
    if (!isAndroidSupported) {
      return null;
    }

    try {
      final (currentVersion, currentBuildNumber) = await getInstalledVersion();
      final android = await _fetchAndroidManifest();
      if (android == null) {
        return null;
      }

      final channelNode = offlineBuild
          ? (android['offline'] as Map<String, dynamic>?)
          : (android['online'] as Map<String, dynamic>?);
      final source = channelNode ?? android;

      final onlineApkUrl = (source['apk_url'] as String?) ??
          (source['fallback_apk_url'] as String?) ??
          (android['apk_url'] as String?) ??
          (android['fallback_apk_url'] as String?) ??
          '';
      final offlineApkUrl = (source['offline_apk_url'] as String?) ??
          (source['apk_url'] as String?) ??
          (android['offline_apk_url'] as String?) ??
          (android['fallback_offline_apk_url'] as String?) ??
          '';
      final info = AppVersionInfo(
        currentVersion: currentVersion,
        currentBuildNumber: currentBuildNumber,
        latestVersion: (source['latest_version'] as String?) ??
            (android['latest_version'] as String?) ??
            currentVersion,
        latestBuildNumber:
            (source['latest_build_number'] as num?)?.toInt() ??
                (android['latest_build_number'] as num?)?.toInt() ??
                currentBuildNumber,
        minSupportedBuildNumber:
            (source['min_supported_build_number'] as num?)?.toInt() ??
                (android['min_supported_build_number'] as num?)?.toInt() ??
                1,
        apkUrl: offlineBuild ? offlineApkUrl : onlineApkUrl,
        offlineApkUrl: offlineApkUrl,
        releaseNotes: (source['release_notes'] as String?) ??
            (android['release_notes'] as String?) ??
            '',
      );

      return info.hasUpdate ? info : null;
    } catch (_) {
      return null;
    }
  }

  Future<String> downloadAndInstallApk(
    AppVersionInfo info, {
    required void Function(double progress) onProgress,
  }) async {
    final cacheDir =
        await _channel.invokeMethod<String>('getUpdateCacheDir');
    if (cacheDir == null || cacheDir.isEmpty) {
      throw Exception('Direktori cache update tidak tersedia.');
    }

    final filePath =
        '$cacheDir/omahkas-v${info.latestVersion}-${info.latestBuildNumber}.apk';
    final selectedApkUrl = offlineBuild
        ? (info.offlineApkUrl ?? '')
        : info.apkUrl;
    if (selectedApkUrl.isEmpty) {
      throw Exception('APK pembaruan untuk varian ini belum tersedia.');
    }

    final fallbackApkUrl =
        offlineBuild ? _githubOfflineApkUrl : _githubOnlineApkUrl;

    Future<void> downloadFrom(String url) => downloadDio.download(
          url,
          filePath,
          onReceiveProgress: (received, total) {
            if (total > 0) {
              onProgress((received / total).clamp(0.0, 1.0));
            }
          },
        );

    try {
      await downloadFrom(selectedApkUrl);
    } catch (_) {
      // Fallback to GitHub raw APK if hosting blocks direct APK download
      if (selectedApkUrl == fallbackApkUrl) rethrow;
      await downloadFrom(fallbackApkUrl);
    }

    final status = await _channel.invokeMethod<String>(
      'installApk',
      {'filePath': filePath},
    );

    return status ?? 'started';
  }
}

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  ref.watch(offlineBuildProvider);
  final offline = ref.read(isOfflineBuildProvider);
  return AppUpdateService(
    apiClient: ref.watch(apiClientProvider),
    // Update metadata is the only network check allowed in the offline build.
    downloadDio: Dio(),
    offlineBuild: offline,
  );
});
