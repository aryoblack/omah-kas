import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/network/api_client.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../domain/entities/user_entity.dart';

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
    return const AuthState(status: AuthStatus.unauthenticated);
  }

  Future<void> checkSession() async {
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
    final repo = ref.read(authRepositoryProvider);
    await repo.logout();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }
}

final authNotifierProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
