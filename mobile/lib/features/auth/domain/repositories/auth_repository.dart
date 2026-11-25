import '../entities/user_entity.dart';

abstract class AuthRepository {
  Future<UserEntity?> restoreSession();

  Future<UserEntity> login({
    required String email,
    required String password,
  });

  Future<UserEntity> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    String? phone,
    String? familyName,
  });

  Future<void> logout();

  Future<FamilySummaryEntity> createFamily({
    required String name,
    String currencyCode = 'IDR',
  });

  Future<FamilySummaryEntity> acceptInvitation({
    required String invitationCode,
  });

  Future<void> switchFamily(int familyId);

  Future<List<Map<String, dynamic>>> fetchFamilyMembers(int familyId);

  Future<String> createInvitation({
    required int familyId,
    required String role,
    String? email,
  });

  Future<void> resetFamilyData({
    required int familyId,
    required String mode,
    required String password,
    required String confirmation,
  });

  Future<void> resetPersonalData({
    required int familyId,
    required String password,
    required String confirmation,
  });
}
