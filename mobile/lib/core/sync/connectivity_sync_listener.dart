import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../database/app_database.dart';
import '../network/api_client.dart';
import 'sync_engine.dart';

class ConnectivitySyncCoordinator {
  final Ref ref;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _isSyncing = false;

  ConnectivitySyncCoordinator(this.ref);

  void start() {
    if (ref.read(isOfflineBuildProvider) || kIsWeb || _subscription != null) {
      return;
    }
    try {
      _subscription = Connectivity().onConnectivityChanged.listen((results) {
        final hasNetwork =
            results.isNotEmpty && !results.contains(ConnectivityResult.none);
        if (hasNetwork) {
          _triggerPendingSync();
        }
      });
    } catch (_) {
      // Ignore on test/unsupported environments
    }
  }

  Future<void> _triggerPendingSync() async {
    if (_isSyncing) {
      return;
    }
    final authState = ref.read(authNotifierProvider);
    final family = authState.activeFamily;
    if (authState.status != AuthStatus.authenticated || family == null) {
      return;
    }

    _isSyncing = true;
    try {
      final pending =
          await ref.read(appDatabaseProvider).getPendingOutboxCount(family.id);
      if (pending > 0) {
        await ref.read(syncEngineProvider).synchronize(family.id);
      }
    } catch (_) {
      // Exponential backoff in SyncEngine handles retry cleanly
    } finally {
      _isSyncing = false;
    }
  }

  void dispose() {
    _subscription?.cancel();
    _subscription = null;
  }
}

final connectivitySyncCoordinatorProvider =
    Provider<ConnectivitySyncCoordinator>((ref) {
  final coordinator = ConnectivitySyncCoordinator(ref);
  ref.listen(offlineBuildProvider, (previous, next) {
    if (next is AsyncData<bool> && next.value) coordinator.dispose();
  });
  ref.onDispose(coordinator.dispose);
  return coordinator;
});
