import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart' as fa;
import 'package:randomchat/core/providers.dart';

class AuthRepo {
  final fa.FirebaseAuth auth;

  AuthRepo({required this.auth});

  // ── Current user ──
  fa.User? get currentUser => auth.currentUser;
  bool get isEmailVerified => currentUser?.emailVerified ?? false;

  // ── Auth state stream ──
  Stream<fa.User?> authStateChanges() => auth.authStateChanges();

  // ── Sign up with email + password ──
  Future<fa.UserCredential> signUpWithEmail({
    required String email,
    required String password,
  }) {
    return auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  // ── Sign in with email + password ──
  Future<fa.UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) {
    return auth.signInWithEmailAndPassword(email: email, password: password);
  }

  // ── Email verification ──
  Future<void> sendVerificationEmail() async {
    final fa.User? user = currentUser;
    if (user != null && !user.emailVerified) {
      await user.sendEmailVerification();
    }
  }

  /// Reloads user data from Firebase to pick up `emailVerified` changes.
  Future<void> reloadUser() async {
    await currentUser?.reload();
  }

  /// After reload, check whether email was verified.
  Future<bool> checkEmailVerified() async {
    await reloadUser();
    // `currentUser` reflects the reloaded state.
    return auth.currentUser?.emailVerified ?? false;
  }

  // ── Password reset ──
  Future<void> sendPasswordResetEmail(String email) {
    return auth.sendPasswordResetEmail(email: email);
  }

  // ── Sign out ──
  Future<void> signOut() => auth.signOut();

  // ── Delete account (cleanup if verification abandoned) ──
  Future<void> deleteAccount() async {
    await currentUser?.delete();
  }
}

// ── Providers ──
final Provider<AuthRepo> authRepoProvider = Provider<AuthRepo>((ref) {
  final fa.FirebaseAuth auth = ref.read(firebaseAuthProvider);
  return AuthRepo(auth: auth);
});

final StreamProvider<fa.User?> authStateProvider = StreamProvider<fa.User?>(
  (ref) => ref.read(authRepoProvider).authStateChanges(),
);
