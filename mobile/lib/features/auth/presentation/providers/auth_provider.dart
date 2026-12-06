import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../domain/entities/user_entity.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/security/secure_storage_service.dart';

enum AuthStatus { initial, unauthenticated, onboardingFamily, authenticated }

class AuthState {
  final AuthStatus status;
  final UserEntity? user;
  final bool isLoading;
  final String? errorMessage;

  const AuthState({
    this.status = AuthStatus.initial,
    this.user,
    this.isLoading = false,
    this.errorMessage,
  });

  FamilySummaryEntity? get activeFamily => user?.activeFamily;

  AuthState copyWith({
    AuthStatus? status,
    UserEntity? user,
    bool clearUser = false,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    ref.listen(offlineBuildProvider, (_, __) => _restoreOfflineSession());
    final sub =
        ref.read(sessionExpiredControllerProvider).stream.listen((_) {
      if (state.status != AuthStatus.unauthenticated) {
        state = const AuthState(
          status: AuthStatus.unauthenticated,
          errorMessage: 'Sesi Anda telah berakhir. Silakan masuk kembali.',
        );
      }
    });
    ref.onDispose(sub.cancel);
    Future.microtask(_restoreOfflineSession);
    return const AuthState(status: AuthStatus.initial);
  }

  Future<void> _restoreOfflineSession() async {
    if (!ref.read(isOfflineBuildProvider)) {
      await checkSession();
      return;
    }
    final storage = ref.read(secureStorageProvider);
    final name = await storage.getOfflineUserName();
    if (name == null || name.isEmpty) {
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }
    final family = await storage.getOfflineFamily();
    await ref.read(appDatabaseProvider).seedOfflineDefaults();
    state = AuthState(
      status: AuthStatus.authenticated,
      user: UserEntity(
        id: 1,
        uuid: 'offline-user',
        name: name,
        email: 'offline@local',
        defaultFamilyId: 1,
        families: [FamilySummaryEntity(
          id: 1, uuid: 'offline-family', name: family ?? 'Keuangan Saya',
        )],
      ),
    );
  }

  Future<bool> setupOffline({required String name, required String family}) async {
    final cleanName = name.trim();
    final cleanFamily = family.trim();
    if (cleanName.isEmpty || cleanFamily.isEmpty) return false;
    final storage = ref.read(secureStorageProvider);
    await storage.saveOfflineProfile(cleanName, cleanFamily);
    await ref.read(appDatabaseProvider).seedOfflineDefaults();
    await _restoreOfflineSession();
    return true;
  }

  Future<void> checkSession() async {
    if (ref.read(isOfflineBuildProvider)) {
      await _restoreOfflineSession();
      return;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    final repo = ref.read(authRepositoryProvider);
    final user = await repo.restoreSession();
    if (user == null) {
      state = const AuthState(
        status: AuthStatus.unauthenticated,
        isLoading: false,
      );
      return;
    }

    state = AuthState(
      status: user.families.isEmpty
          ? AuthStatus.onboardingFamily
          : AuthStatus.authenticated,
      user: user,
      isLoading: false,
    );
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    if (ref.read(isOfflineBuildProvider)) return false;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final repo = ref.read(authRepositoryProvider);
      final user = await repo.login(email: email, password: password);
      state = AuthState(
        status: user.families.isEmpty
            ? AuthStatus.onboardingFamily
            : AuthStatus.authenticated,
        user: user,
        isLoading: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    String? phone,
    String? familyName,
  }) async {
    if (ref.read(isOfflineBuildProvider)) return false;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final repo = ref.read(authRepositoryProvider);
      final user = await repo.register(
        name: name,
        email: email,
        password: password,
        passwordConfirmation: passwordConfirmation,
        phone: phone,
        familyName: familyName,
      );
      state = AuthState(
        status: user.families.isEmpty
            ? AuthStatus.onboardingFamily
            : AuthStatus.authenticated,
        user: user,
        isLoading: false,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<bool> createFamily(String familyName) async {
    if (ref.read(isOfflineBuildProvider)) return setupOffline(
      name: state.user?.name ?? 'Pengguna', family: familyName,
    );
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final repo = ref.read(authRepositoryProvider);
      await repo.createFamily(name: familyName);
      final refreshed = await repo.restoreSession();
      if (refreshed != null) {
        state = AuthState(
          status: AuthStatus.authenticated,
          user: refreshed,
          isLoading: false,
        );
      }
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<bool> acceptInvitation(String invitationCode) async {
    if (ref.read(isOfflineBuildProvider)) return false;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final repo = ref.read(authRepositoryProvider);
      await repo.acceptInvitation(invitationCode: invitationCode);
      final refreshed = await repo.restoreSession();
      if (refreshed != null) {
        state = AuthState(
          status: AuthStatus.authenticated,
          user: refreshed,
          isLoading: false,
        );
      }
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
      return false;
    }
  }

  Future<void> switchActiveFamily(int familyId) async {
    if (ref.read(isOfflineBuildProvider)) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final repo = ref.read(authRepositoryProvider);
      await repo.switchFamily(familyId);
      final refreshed = await repo.restoreSession();
      if (refreshed != null) {
        state = AuthState(
          status: AuthStatus.authenticated,
          user: refreshed,
          isLoading: false,
        );
      }
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.toString());
    }
  }

  Future<void> logout() async {
    if (ref.read(isOfflineBuildProvider)) {
      await ref.read(secureStorageProvider).clearOfflineProfile();
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }
    final repo = ref.read(authRepositoryProvider);
    await repo.logout();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

final authNotifierProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
