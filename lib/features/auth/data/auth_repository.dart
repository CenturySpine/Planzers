import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:planerz/core/firebase/app_public_hosts.dart';
import 'package:planerz/core/firebase/firebase_target.dart';
import 'package:planerz/core/firebase/firebase_target_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    auth: FirebaseAuth.instance,
    googleSignIn: GoogleSignIn.instance,
    firebaseTarget: ref.watch(firebaseTargetProvider),
  );
});

class AuthRepository {
  AuthRepository({
    required this.auth,
    required this.googleSignIn,
    required this.firebaseTarget,
  });

  final FirebaseAuth auth;
  final GoogleSignIn googleSignIn;
  final FirebaseTarget firebaseTarget;
  bool _googleSignInInitialized = false;
  static const String _pendingEmailLinkEmailKey =
      'auth_pending_email_link_email';

  /// Returns null on web when the sign-in was started as a full-page
  /// redirect (popup blocked): the app reloads after Google answers and
  /// the auth gate picks the session up.
  Future<UserCredential?> signInWithGoogle() async {
    final provider = GoogleAuthProvider()
      ..setCustomParameters({
        'prompt': 'select_account',
      });

    if (kIsWeb) {
      try {
        return await auth.signInWithPopup(provider);
      } on FirebaseAuthException catch (error) {
        // Embedded browsers often block popups: fall back to a redirect,
        // which needs no popup window.
        if (error.code == 'auth/popup-blocked') {
          await auth.signInWithRedirect(provider);
          return null;
        }
        rethrow;
      }
    }

    final isDesktop = defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.macOS;
    if (isDesktop) {
      throw UnsupportedError(
        'Google Sign-In n est pas disponible sur Desktop pour cette app. '
        'Teste sur Android, iOS, ou Web.',
      );
    }

    // On mobile, use the native Google Sign-In flow to avoid browser
    // redirection issues and ensure return to the app.
    if (!_googleSignInInitialized) {
      await googleSignIn.initialize();
      _googleSignInInitialized = true;
    }

    final googleUser = await googleSignIn.authenticate();
    final googleAuth = googleUser.authentication;
    final credential = GoogleAuthProvider.credential(
      idToken: googleAuth.idToken,
    );
    return auth.signInWithCredential(credential);
  }

  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) {
    return auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<UserCredential> createUserWithEmailAndPassword({
    required String email,
    required String password,
  }) {
    return auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  bool isSignInWithEmailLink(String emailLink) {
    return auth.isSignInWithEmailLink(emailLink);
  }

  Future<void> sendSignInLinkToEmail(String email) async {
    await auth.sendSignInLinkToEmail(
      email: email,
      actionCodeSettings: _buildEmailLinkSettings(),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pendingEmailLinkEmailKey, email);
  }

  Future<String?> consumePendingEmailLinkEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(_pendingEmailLinkEmailKey);
    if (email == null || email.trim().isEmpty) {
      return null;
    }
    await prefs.remove(_pendingEmailLinkEmailKey);
    return email;
  }

  Future<UserCredential> signInWithEmailLink({
    required String email,
    required String emailLink,
  }) {
    return auth.signInWithEmailLink(
      email: email,
      emailLink: emailLink,
    );
  }

  Uri _signInEmailLinkUri() {
    if (kIsWeb) {
      return Uri.parse(Uri.base.origin).replace(path: '/sign-in');
    }
    final appBaseUri = publicAppBaseUriForTarget(firebaseTarget);
    return appBaseUri.replace(path: '/sign-in');
  }

  ActionCodeSettings _buildEmailLinkSettings() {
    return ActionCodeSettings(
      url: _signInEmailLinkUri().toString(),
      handleCodeInApp: true,
    );
  }
}
