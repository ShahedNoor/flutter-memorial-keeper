import 'package:memorialkeeper/src/utils/utils.dart';
import 'package:memorialkeeper/src/features/auth/domain/entities/user.dart';

abstract class AuthRepository {
  /// Stream of auth state changes. Emits AppUser when authenticated, null when not.
  Stream<AppUser?> get onAuthStateChanged;

  /// Sign in with email and password
  FutureEither<AppUser> login({
    required String email,
    required String password,
  });

  /// Sign up with email, password, and optional name
  FutureEither<AppUser> signUp({
    required String name,
    required String email,
    required String password,
  });

  /// Sign in with Google
  FutureEither<AppUser> loginWithGoogle();

  /// Send a password reset email
  FutureEither<void> forgotPassword({
    required String email,
  });

  /// Sign out the current user
  FutureEither<void> logout();

  /// Permanently delete the signed-in account and its cloud data.
  /// Fails with [ReauthenticationRequiredFailure] if a fresh sign-in is needed.
  FutureEither<void> deleteAccount();

  /// Check if the user is currently authenticated natively
  FutureEither<AppUser?> checkAuthState();

  /// Update user profile details (name, photo, date of birth)
  FutureEither<AppUser> updateProfile({
    required String userId,
    String? name,
    String? photoUrl,
    String? dateOfBirth,
  });
}

