import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'app_update_service.dart';

class AppUpdateDialog extends StatefulWidget {
  final AppVersionInfo versionInfo;
  final AppUpdateService updateService;

  const AppUpdateDialog({
    super.key,
    required this.versionInfo,
    required this.updateService,
  });

  static Future<void> show(
    BuildContext context, {
    required AppVersionInfo versionInfo,
    required AppUpdateService updateService,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: !versionInfo.isForceUpdate,
      builder: (_) => AppUpdateDialog(
        versionInfo: versionInfo,
        updateService: updateService,
      ),
    );
  }

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  String? _statusMessage;
  String? _errorMessage;

  Future<void> _startUpdate() async {
    setState(() {
      _downloading = true;
      _progress = 0;
      _statusMessage = 'Mengunduh pembaruan APK...';
      _errorMessage = null;
    });

    try {
      final result = await widget.updateService.downloadAndInstallApk(
        widget.versionInfo,
        onProgress: (value) {
          if (!mounted) {
            return;
          }
          setState(() {
            _progress = value;
            _statusMessage =
                'Mengunduh pembaruan... ${(value * 100).toStringAsFixed(0)}%';
          });
        },
      );

      if (!mounted) {
        return;
      }

      if (result == 'needs_permission') {
        setState(() {
          _downloading = false;
          _statusMessage =
              'Izinkan pemasangan dari sumber tidak dikenal di Pengaturan Android, lalu tekan Update Sekarang lagi.';
        });
      } else {
        setState(() {
          _downloading = false;
          _statusMessage = 'Installer Android dibuka. Ikuti langkah di layar.';
        });
      }
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _downloading = false;
        _errorMessage = 'Gagal mengunduh update: $e';
        _statusMessage = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.versionInfo;
    final theme = Theme.of(context);

    return PopScope(
      canPop: !info.isForceUpdate && !_downloading,
      child: AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.system_update_rounded, color: AppColors.primary),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                info.isForceUpdate
                    ? 'Update Wajib Tersedia'
                    : 'Update Tersedia',
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Versi baru v${info.latestVersion} (build ${info.latestBuildNumber}) tersedia.\n'
              'Versi terpasang: v${info.currentVersion} (build ${info.currentBuildNumber}).',
              style: theme.textTheme.bodyMedium,
            ),
            if (info.releaseNotes.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  info.releaseNotes,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
            if (_downloading) ...[
              const SizedBox(height: AppSpacing.lg),
              LinearProgressIndicator(value: _progress > 0 ? _progress : null),
            ],
            if (_statusMessage != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(_statusMessage!, style: theme.textTheme.bodySmall),
            ],
            if (_errorMessage != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _errorMessage!,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.expense),
              ),
            ],
          ],
        ),
        actions: [
          if (!info.isForceUpdate && !_downloading)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Nanti'),
            ),
          ElevatedButton.icon(
            onPressed: _downloading ? null : _startUpdate,
            icon: const Icon(Icons.download_rounded),
            label: Text(_downloading ? 'Mengunduh...' : 'Update Sekarang'),
          ),
        ],
      ),
    );
  }
}
