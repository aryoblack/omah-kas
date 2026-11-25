import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/security/secure_storage_service.dart';
import '../../domain/entities/user_entity.dart';
import '../../domain/repositories/auth_repository.dart';

class AuthRepositoryImpl implements AuthRepository {
  final ApiClient apiClient;
  final SecureStorageDataSource secureStorage;

  const AuthRepositoryImpl({
    required this.apiClient,
    required this.secureStorage,
  });

  @override
  Future<UserEntity?> restoreSession() async {
    final token = await secureStorage.getAccessToken();
    if (token == null || token.isEmpty) {
      return null;
    }

    try {
      final response = await apiClient.get('/auth/me');
      final data = response['data'] as Map<String, dynamic>;
      final user = UserEntity.fromJson(data);
      if (user.activeFamily != null) {
        await secureStorage.saveActiveFamilyId(
          user.activeFamily!.id.toString(),
        );
      }
      return user;
    } catch (_) {
      await secureStorage.clearAccessToken();
      await secureStorage.clearActiveFamilyId();
      return null;
    }
  }

  @override
  Future<UserEntity> login({
    required String email,
    required String password,
  }) async {
    final deviceId = await secureStorage.getOrCreateDeviceId();
    final response = await apiClient.post(
      '/auth/login',
      data: {
        'email': email,
        'password': password,
        'device_identifier': deviceId,
        'device_name': 'Family Finance Mobile',
        'platform': 'android',
      },
    );

    final data = response['data'] as Map<String, dynamic>;
    final token = (data['access_token'] as String?) ?? '';
    await secureStorage.saveAccessToken(token);

    final user = UserEntity.fromJson(data['user'] as Map<String, dynamic>);
    if (user.activeFamily != null) {
      await secureStorage.saveActiveFamilyId(user.activeFamily!.id.toString());
    }
    return user;
  }

  @override
  Future<UserEntity> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    String? phone,
    String? familyName,
  }) async {
    final deviceId = await secureStorage.getOrCreateDeviceId();
    final response = await apiClient.post(
      '/auth/register',
      data: {
        'name': name,
        'email': email,
        'phone': phone,
        'password': password,
        'password_confirmation': passwordConfirmation,
        if (familyName != null && familyName.trim().isNotEmpty)
          'family_name': familyName.trim(),
        'currency_code': 'IDR',
        'device_identifier': deviceId,
        'device_name': 'Family Finance Mobile',
        'platform': 'android',
      },
    );

    final data = response['data'] as Map<String, dynamic>;
    final token = (data['access_token'] as String?) ?? '';
    await secureStorage.saveAccessToken(token);

    final user = UserEntity.fromJson(data['user'] as Map<String, dynamic>);
    if (user.activeFamily != null) {
      await secureStorage.saveActiveFamilyId(user.activeFamily!.id.toString());
    }
    return user;
  }

  @override
  Future<void> logout() async {
    try {
      await apiClient.post('/auth/logout');
    } catch (_) {
      // Ignore network errors on logout and always wipe local credentials
    } finally {
      await secureStorage.clearAccessToken();
      await secureStorage.clearActiveFamilyId();
    }
  }

  @override
  Future<FamilySummaryEntity> createFamily({
    required String name,
    String currencyCode = 'IDR',
  }) async {
    final response = await apiClient.post(
      '/families',
      data: {
        'name': name,
        'currency_code': currencyCode,
        'set_as_default': true,
      },
    );
    final family = FamilySummaryEntity.fromFamilyJson(
      response['data'] as Map<String, dynamic>,
    );
    await secureStorage.saveActiveFamilyId(family.id.toString());
    return family;
  }

  @override
  Future<FamilySummaryEntity> acceptInvitation({
    required String invitationCode,
  }) async {
    final response = await apiClient.post(
      '/invitations/accept',
      data: {'invitation_code': invitationCode.trim()},
    );
    final membership = response['data'] as Map<String, dynamic>;
    final family = FamilySummaryEntity.fromMembershipJson(membership);
    await secureStorage.saveActiveFamilyId(family.id.toString());
    return family;
  }

  @override
  Future<void> switchFamily(int familyId) async {
    await apiClient.post('/families/$familyId/switch');
    await secureStorage.saveActiveFamilyId(familyId.toString());
  }

  @override
  Future<List<Map<String, dynamic>>> fetchFamilyMembers(int familyId) async {
    final response = await apiClient.get('/families/$familyId/members');
    final list = response['data'];
    if (list is List) {
      return list.whereType<Map<String, dynamic>>().toList();
    }
    return const [];
  }

  @override
  Future<String> createInvitation({
    required int familyId,
    required String role,
    String? email,
  }) async {
    final response = await apiClient.post(
      '/families/$familyId/invitations',
      data: {
        'role': role,
        if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      },
    );
    final data = response['data'] as Map<String, dynamic>;
    return (data['invitation_code'] as String?) ?? '';
  }

  @override
  Future<void> resetFamilyData({
    required int familyId,
    required String mode,
    required String password,
    required String confirmation,
  }) async {
    await apiClient.post(
      '/families/$familyId/reset',
      data: {
        'mode': mode,
        'password': password,
        'confirmation': confirmation,
      },
    );
  }

  @override
  Future<void> resetPersonalData({
    required int familyId,
    required String password,
    required String confirmation,
  }) async {
    await apiClient.post(
      '/families/$familyId/reset-personal',
      data: {
        'password': password,
        'confirmation': confirmation,
      },
    );
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    apiClient: ref.watch(apiClientProvider),
    secureStorage: ref.watch(secureStorageProvider),
  );
});
