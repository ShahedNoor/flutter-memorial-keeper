import 'dart:async';
import 'dart:io' show Platform;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'google_desktop_auth_service.dart';
import 'r2_storage_service.dart';
import 'local_database_service.dart';
import '../utils/utils.dart';
import '../config/app_config.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  FirebaseAuth get _firebaseAuth => AppConfig.firebaseAuth;
  FirebaseFirestore get _firestore => AppConfig.firestore;

  /// Stream of auth state changes. Emits the current user map with Firestore profile or null.
  Stream<Map<String, dynamic>?> get authStateChanges {
    return logAuthStateChanges(
      _firebaseAuth.authStateChanges().asyncMap((User? user) async {
        if (user == null) return null;
        try {
          final doc = await _firestore.collection('users').doc(user.uid).get();
          if (doc.exists && doc.data() != null) {
            final data = doc.data()!;
            return {
              'id': user.uid,
              'email': data['email']?.toString() ?? user.email ?? '',
              'name': data['name']?.toString() ?? user.displayName ?? '',
              'photoUrl': data['photoUrl']?.toString() ?? user.photoURL,
              'dateOfBirth': data['dateOfBirth']?.toString(),
            };
          }
        } catch (_) {}
        return {
          'id': user.uid,
          'email': user.email ?? '',
          'name': user.displayName ?? '',
          'photoUrl': user.photoURL,
          'dateOfBirth': null,
        };
      }),
      userIdOf: (user) => user['id'] as String? ?? '',
    );
  }

  FutureEither<Map<String, dynamic>?> login({
    required String email,
    required String password,
  }) async {
    return runTask(
      () async {
        final credentials = await _firebaseAuth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
        final user = credentials.user;
        if (user == null) return null;

        try {
          final doc = await _firestore.collection('users').doc(user.uid).get();
          if (doc.exists && doc.data() != null) {
            final data = doc.data()!;
            return {
              'id': user.uid,
              'email': data['email']?.toString() ?? user.email ?? email,
              'name': data['name']?.toString() ?? user.displayName ?? '',
              'photoUrl': data['photoUrl']?.toString() ?? user.photoURL,
              'dateOfBirth': data['dateOfBirth']?.toString(),
            };
          }
        } catch (_) {}

        // Fallback: create doc if it did not exist
        final fallbackData = {
          'id': user.uid,
          'email': user.email ?? email,
          'name': user.displayName ?? '',
          'photoUrl': user.photoURL,
          'dateOfBirth': null,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        };
        await _firestore
            .collection('users')
            .doc(user.uid)
            .set(fallbackData, SetOptions(merge: true));

        return {
          'id': user.uid,
          'email': user.email ?? email,
          'name': user.displayName ?? '',
          'photoUrl': user.photoURL,
          'dateOfBirth': null,
        };
      },
      operation: 'auth.login',
      category: LogCategory.auth,
      context: {'method': 'email'},
      requiresNetwork: true,
    );
  }

  FutureEither<Map<String, dynamic>?> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    return runTask(
      () async {
        final credentials = await _firebaseAuth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        final user = credentials.user;
        if (user == null) return null;

        await user.updateDisplayName(name);

        final userData = {
          'id': user.uid,
          'email': user.email ?? email,
          'name': name,
          'photoUrl': user.photoURL,
          'dateOfBirth': null,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        };

        // Persist to Firestore 'users' collection
        await _firestore
            .collection('users')
            .doc(user.uid)
            .set(userData, SetOptions(merge: true));

        return {
          'id': user.uid,
          'email': user.email ?? email,
          'name': name,
          'photoUrl': user.photoURL,
          'dateOfBirth': null,
        };
      },
      operation: 'auth.signUp',
      category: LogCategory.auth,
      context: {'method': 'email'},
      requiresNetwork: true,
    );
  }

  FutureEither<void> forgotPassword({required String email}) async {
    return runTask(
      () async {
        await _firebaseAuth.sendPasswordResetEmail(email: email);
      },
      operation: 'auth.forgotPassword',
      category: LogCategory.auth,
      requiresNetwork: true,
    );
  }

  bool _isGoogleSignInInitialized = false;

  Future<void> _ensureGoogleSignInInitialized() async {
    if (!_isGoogleSignInInitialized) {
      try {
        await GoogleSignIn.instance.initialize(
          serverClientId:
              '1081913766740-1obhmdj6svbmq3uutps664tpr8m58esa.apps.googleusercontent.com',
        );
      } catch (_) {
        // Safe if already initialized
      }
      _isGoogleSignInInitialized = true;
    }
  }

  /// `google_sign_in` has no Windows/Linux implementation; desktop uses the
  /// browser-based flow in [GoogleDesktopAuthService] instead.
  bool get _isDesktop => Platform.isWindows || Platform.isLinux;

  Future<OAuthCredential?> _mobileGoogleCredential() async {
    await _ensureGoogleSignInInitialized();

    final GoogleSignInAccount account;
    try {
      account = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }

    final String? idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const ServerFailure('No ID token received from Google sign-in.');
    }
    return GoogleAuthProvider.credential(idToken: idToken);
  }

  Future<OAuthCredential?> _desktopGoogleCredential() async {
    final tokens = await GoogleDesktopAuthService.instance.authenticate();
    if (tokens == null) return null;
    return GoogleAuthProvider.credential(
      idToken: tokens.idToken,
      accessToken: tokens.accessToken,
    );
  }

  FutureEither<Map<String, dynamic>?> loginWithGoogle() async {
    return runTask(
      () async {
        final credential = _isDesktop
            ? await _desktopGoogleCredential()
            : await _mobileGoogleCredential();
        // null → the user cancelled the Google dialog / browser flow
        if (credential == null) return null;

        final userCredential =
            await _firebaseAuth.signInWithCredential(credential);
        final user = userCredential.user;
        if (user == null) return null;

        // Ensure user document exists in Firestore 'users' collection
        final userDocRef = _firestore.collection('users').doc(user.uid);
        final docSnap = await userDocRef.get();

        if (!docSnap.exists) {
          final newUserData = {
            'id': user.uid,
            'email': user.email ?? '',
            'name': user.displayName ?? '',
            'photoUrl': user.photoURL,
            'dateOfBirth': null,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          };
          await userDocRef.set(newUserData);
          return {
            'id': user.uid,
            'email': user.email ?? '',
            'name': user.displayName ?? '',
            'photoUrl': user.photoURL,
            'dateOfBirth': null,
          };
        } else {
          final data = docSnap.data();
          await userDocRef.update({'updatedAt': FieldValue.serverTimestamp()});
          return {
            'id': user.uid,
            'email': data?['email']?.toString() ?? user.email ?? '',
            'name': data?['name']?.toString() ?? user.displayName ?? '',
            'photoUrl': data?['photoUrl']?.toString() ?? user.photoURL,
            'dateOfBirth': data?['dateOfBirth']?.toString(),
          };
        }
      },
      operation: 'auth.loginWithGoogle',
      category: LogCategory.auth,
      context: {'method': 'google'},
      requiresNetwork: true,
    );
  }

  FutureEither<void> logout() async {
    return runTask(
      () async {
        if (!_isDesktop) {
          try {
            await GoogleSignIn.instance.signOut();
          } catch (e) {
            // Not signed in through the plugin — Firebase sign-out still runs.
            AppLogger.warning('Google plugin sign-out skipped: $e',
                category: LogCategory.auth);
          }
        }
        await _firebaseAuth.signOut();
      },
      operation: 'auth.logout',
      category: LogCategory.auth,
      requiresNetwork: true,
    );
  }

  /// Firebase only allows deleting an account shortly after signing in.
  static const Duration _recentLoginWindow = Duration(minutes: 5);

  /// Permanently deletes the signed-in user's account and cloud data:
  /// photos in R2, memorials and profile in Firestore, then the Firebase user.
  ///
  /// The recent-login check runs first, so nothing is deleted when Firebase
  /// would refuse the final step. Memorials saved on this device are kept.
  FutureEither<void> deleteAccount() async {
    return runTask(
      () async {
        final user = _firebaseAuth.currentUser;
        if (user == null) {
          throw const ServerFailure('No signed-in account to delete.');
        }

        final authTime = (await user.getIdTokenResult(true)).authTime;
        if (authTime == null ||
            DateTime.now().difference(authTime) > _recentLoginWindow) {
          throw const ReauthenticationRequiredFailure(
            'Please sign in again before deleting your account.',
          );
        }

        // 1. Photos (any failure aborts before data or account are removed).
        final photos = await R2StorageService.instance.deleteAllUserFiles();
        photos.fold((failure) => throw failure, (_) {});

        // 2. Firestore: memorials, then the profile document.
        final userDoc = _firestore.collection('users').doc(user.uid);
        final memorials = await userDoc.collection('memorials').get();
        for (var i = 0; i < memorials.docs.length; i += 400) {
          final batch = _firestore.batch();
          for (final doc in memorials.docs.skip(i).take(400)) {
            batch.delete(doc.reference);
          }
          await batch.commit();
        }
        await userDoc.delete();

        // 3. The Firebase account itself.
        try {
          await user.delete();
        } on FirebaseAuthException catch (e) {
          if (e.code == 'requires-recent-login') {
            throw ReauthenticationRequiredFailure(
              'Please sign in again before deleting your account.',
              error: e,
            );
          }
          rethrow;
        }

        // 4. The account's memorials on this device become guest memorials
        //    again, so they stay visible and can join another account.
        await LocalDatabaseService.instance.releaseAccountMemorials(user.uid);

        if (!_isDesktop) {
          try {
            await GoogleSignIn.instance.signOut();
          } catch (e) {
            AppLogger.warning('Google plugin sign-out skipped: $e',
                category: LogCategory.auth);
          }
        }
      },
      operation: 'auth.deleteAccount',
      category: LogCategory.auth,
      requiresNetwork: true,
    );
  }

  FutureEither<Map<String, dynamic>?> getCurrentUser() async {
    return runTask(
      () async {
        final user = _firebaseAuth.currentUser;
        if (user == null) return null;
        try {
          final doc = await _firestore.collection('users').doc(user.uid).get();
          if (doc.exists && doc.data() != null) {
            final data = doc.data()!;
            return {
              'id': user.uid,
              'email': data['email']?.toString() ?? user.email ?? '',
              'name': data['name']?.toString() ?? user.displayName ?? '',
              'photoUrl': data['photoUrl']?.toString() ?? user.photoURL,
              'dateOfBirth': data['dateOfBirth']?.toString(),
            };
          }
        } catch (_) {}
        return {
          'id': user.uid,
          'email': user.email ?? '',
          'name': user.displayName ?? '',
          'photoUrl': user.photoURL,
          'dateOfBirth': null,
        };
      },
      operation: 'auth.getCurrentUser',
      category: LogCategory.auth,
    );
  }

  /// Update user profile data in Firestore and Firebase Auth
  FutureEither<Map<String, dynamic>> updateProfile({
    required String userId,
    String? name,
    String? photoUrl,
    String? dateOfBirth,
  }) async {
    return runTask(
      () async {
        final updates = <String, dynamic>{
          'updatedAt': FieldValue.serverTimestamp(),
          'dateOfBirth': dateOfBirth,
          'photoUrl': photoUrl,
        };
        if (name != null) updates['name'] = name;

        await _firestore
            .collection('users')
            .doc(userId)
            .set(updates, SetOptions(merge: true));

        final currentUser = _firebaseAuth.currentUser;
        if (currentUser != null) {
          if (name != null && name.isNotEmpty) {
            await currentUser.updateDisplayName(name);
          }
          await currentUser.updatePhotoURL(photoUrl);
        }

        final doc = await _firestore.collection('users').doc(userId).get();
        final data = doc.data() ?? {};
        return {
          'id': userId,
          'email': data['email']?.toString() ?? currentUser?.email ?? '',
          'name': data['name']?.toString() ?? name ?? '',
          'photoUrl': data['photoUrl']?.toString(),
          'dateOfBirth': data['dateOfBirth']?.toString(),
        };
      },
      operation: 'auth.updateProfile',
      category: LogCategory.auth,
      requiresNetwork: true,
    );
  }

  void dispose() {
    // Firebase manages its own streams
  }
}
