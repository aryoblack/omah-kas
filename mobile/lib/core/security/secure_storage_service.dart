import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

abstract class SecureStorageDataSource {
  Future<String?> getAccessToken();
  Future<void> saveAccessToken(String token);
  Future<void> clearAccessToken();

  Future<String?> getActiveFamilyId();
  Future<void> saveActiveFamilyId(String familyId);
  Future<void> clearActiveFamilyId();

  Future<String> getOrCreateDeviceId();
  Future<String?> getOfflineUserName();
  Future<String?> getOfflineFamily();
  Future<void> saveOfflineProfile(String name, String family);
  Future<void> clearOfflineProfile();
}

class FlutterSecureStorageDataSource implements SecureStorageDataSource {
  static const _keyAccessToken = 'ff_sanctum_access_token';
  static const _keyActiveFamilyId = 'ff_active_family_id';
  static const _keyDeviceId = 'ff_device_uuid';
  static const _keyOfflineName = 'ff_offline_name';
  static const _keyOfflineFamily = 'ff_offline_family';

  final FlutterSecureStorage _storage;

  const FlutterSecureStorageDataSource([
    this._storage = const FlutterSecureStorage(),
  ]);

  @override
  Future<String?> getAccessToken() => _storage.read(key: _keyAccessToken);

  @override
  Future<void> saveAccessToken(String token) =>
      _storage.write(key: _keyAccessToken, value: token);

  @override
  Future<void> clearAccessToken() => _storage.delete(key: _keyAccessToken);

  @override
  Future<String?> getActiveFamilyId() => _storage.read(key: _keyActiveFamilyId);

  @override
  Future<void> saveActiveFamilyId(String familyId) =>
      _storage.write(key: _keyActiveFamilyId, value: familyId);

  @override
  Future<void> clearActiveFamilyId() =>
      _storage.delete(key: _keyActiveFamilyId);

  @override
  Future<String> getOrCreateDeviceId() async {
    final existing = await _storage.read(key: _keyDeviceId);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final created = const Uuid().v7();
    await _storage.write(key: _keyDeviceId, value: created);
    return created;
  }

  @override
  Future<String?> getOfflineUserName() => _storage.read(key: _keyOfflineName);
  @override
  Future<String?> getOfflineFamily() => _storage.read(key: _keyOfflineFamily);
  @override
  Future<void> saveOfflineProfile(String name, String family) async {
    await _storage.write(key: _keyOfflineName, value: name);
    await _storage.write(key: _keyOfflineFamily, value: family);
  }
  @override
  Future<void> clearOfflineProfile() async {
    await _storage.delete(key: _keyOfflineName);
    await _storage.delete(key: _keyOfflineFamily);
  }
}

class InMemorySecureStorageDataSource implements SecureStorageDataSource {
  String? _token;
  String? _familyId;
  final String _deviceId = const Uuid().v7();

  @override
  Future<String?> getAccessToken() async => _token;

  @override
  Future<void> saveAccessToken(String token) async => _token = token;

  @override
  Future<void> clearAccessToken() async => _token = null;

  @override
  Future<String?> getActiveFamilyId() async => _familyId;

  @override
  Future<void> saveActiveFamilyId(String familyId) async =>
      _familyId = familyId;

  @override
  Future<void> clearActiveFamilyId() async => _familyId = null;

  @override
  Future<String> getOrCreateDeviceId() async => _deviceId;
  @override
  Future<String?> getOfflineUserName() async => null;
  @override
  Future<String?> getOfflineFamily() async => null;
  @override
  Future<void> saveOfflineProfile(String name, String family) async {}
  @override
  Future<void> clearOfflineProfile() async {}
}

final secureStorageProvider = Provider<SecureStorageDataSource>((ref) {
  return const FlutterSecureStorageDataSource();
});
