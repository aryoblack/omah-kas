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
  final String releaseNotes;

  const AppVersionInfo({
    required this.currentVersion,
    required this.currentBuildNumber,
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.minSupportedBuildNumber,
    required this.apkUrl,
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

  final ApiClient apiClient;
  final Dio downloadDio;

  AppUpdateService({
    required this.apiClient,
    Dio? downloadDio,
  }) : downloadDio = downloadDio ?? Dio();

  bool get isAndroidSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<AppVersionInfo?> checkForUpdate() async {
    if (!isAndroidSupported) {
      return null;
    }

    try {
      final localInfo =
          await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
      final currentVersion =
          (localInfo?['versionName'] as String?) ?? '1.0.0';
      final currentBuildNumber =
          (localInfo?['buildNumber'] as num?)?.toInt() ?? 1;

      final response = await apiClient.get('/app-version');
      final data = response['data'] as Map<String, dynamic>?;
      final android = data?['android'] as Map<String, dynamic>?;
      if (android == null) {
        return null;
      }

      final info = AppVersionInfo(
        currentVersion: currentVersion,
        currentBuildNumber: currentBuildNumber,
        latestVersion: (android['latest_version'] as String?) ?? currentVersion,
        latestBuildNumber:
            (android['latest_build_number'] as num?)?.toInt() ??
                currentBuildNumber,
        minSupportedBuildNumber:
            (android['min_supported_build_number'] as num?)?.toInt() ?? 1,
        apkUrl: (android['apk_url'] as String?) ?? '',
        releaseNotes: (android['release_notes'] as String?) ?? '',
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
        '$cacheDir/family-finance-v${info.latestVersion}-${info.latestBuildNumber}.apk';

    await downloadDio.download(
      info.apkUrl,
      filePath,
      onReceiveProgress: (received, total) {
        if (total > 0) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      },
    );

    final status = await _channel.invokeMethod<String>(
      'installApk',
      {'filePath': filePath},
    );

    return status ?? 'started';
  }
}

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  return AppUpdateService(apiClient: ref.watch(apiClientProvider));
});
