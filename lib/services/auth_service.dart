import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';

// Handles all Firebase Authentication logic
// Used by auth_screen.dart and profile_screen.dart
class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email'],
  );

  // Get currently logged in user
  User? get currentUser => _auth.currentUser;

  // Stream that fires whenever login state changes
  // main.dart uses this to auto-navigate
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // ── SIGN UP with email and password ──
  Future<String?> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      // Save display name to Firebase user profile
      await credential.user?.updateDisplayName(name);
      return null; // null = success
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'weak-password':
          return 'Password is too weak. Use at least 6 characters.';
        case 'email-already-in-use':
          return 'An account already exists with this email.';
        case 'invalid-email':
          return 'Please enter a valid email address.';
        default:
          return 'Sign up failed. Please try again.';
      }
    } catch (e) {
      return 'Something went wrong. Please try again.';
    }
  }

  // ── LOGIN with email and password ──
  Future<String?> login({
    required String email,
    required String password,
  }) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      return null; // null = success
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'user-not-found':
          return 'No account found with this email.';
        case 'wrong-password':
          return 'Incorrect password. Please try again.';
        case 'invalid-email':
          return 'Please enter a valid email address.';
        case 'invalid-credential':
          return 'Incorrect email or password.';
        case 'too-many-requests':
          return 'Too many attempts. Please try again later.';
        default:
          return 'Login failed. Please try again.';
      }
    } catch (e) {
      return 'Something went wrong. Please try again.';
    }
  }

  // ── GOOGLE SIGN IN ──
  Future<String?> signInWithGoogle() async {
    try {
      final GoogleSignInAccount? googleUser =
          await _googleSignIn.signIn();
      if (googleUser == null) return 'Sign in cancelled.';

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final userCredential =
          await _auth.signInWithCredential(credential);

      // Save Google access token to Firestore for Gmail API use
      if (googleAuth.accessToken != null &&
          userCredential.user != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(userCredential.user!.uid)
            .set({
          'googleAccessToken': googleAuth.accessToken,
          'googleTokenExpiry': DateTime.now()
              .add(const Duration(hours: 1))
              .millisecondsSinceEpoch,
        }, SetOptions(merge: true));
      }

      return null; // success
    } catch (e) {
      return 'Google sign in failed. Please try again.';
    }
  }

  // ── FORGOT PASSWORD ──
  Future<String?> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
      return null; // success
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        return 'No account found with this email.';
      }
      return 'Failed to send reset email. Try again.';
    } catch (e) {
      return 'Something went wrong. Please try again.';
    }
  }

  // ── REQUEST GOOGLE PERMISSIONS (Gmail + Calendar) ──
  Future<String?> requestGooglePermissions() async {
    try {
      // Always sign in fresh to ensure correct scopes
      final googleSignIn = GoogleSignIn(
        scopes: [
          'email',
          'https://www.googleapis.com/auth/gmail.readonly',
          'https://www.googleapis.com/auth/calendar.readonly',
        ],
      );

      // Sign out first to force scope selection
      await googleSignIn.signOut();
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) return 'Cancelled.';

      final googleAuth = await googleUser.authentication;
      if (googleAuth.accessToken == null) return 'Failed to get token.';

      final uid = _auth.currentUser?.uid;
      if (uid != null) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .set({
          'googleAccessToken': googleAuth.accessToken,
          'googleTokenExpiry': DateTime.now()
              .add(const Duration(hours: 1))
              .millisecondsSinceEpoch,
          'hasGoogleScopes': true,
        }, SetOptions(merge: true));
        debugPrint('✅ Google token saved with full scopes');
      }
      return null;
    } catch (e) {
      debugPrint('Google permissions error: $e');
      return 'Failed to get permissions.';
    }
  }

  // Keep old name for compatibility
  Future<String?> requestGmailPermission() => requestGooglePermissions();

  // ── GET VALID GOOGLE TOKEN ──
  Future<String?> getValidGoogleToken() async {
    try {
      final uid = _auth.currentUser?.uid;
      if (uid == null) return null;

      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      final expiry = doc.data()?['googleTokenExpiry'] as int?;
      final savedToken = doc.data()?['googleAccessToken'] as String?;
      final hasScopes = doc.data()?['hasGoogleScopes'] ?? false;

      // Only return cached token if it has full scopes and isn't expired
      if (expiry != null && savedToken != null && hasScopes) {
        final expiryTime = DateTime.fromMillisecondsSinceEpoch(expiry);
        if (expiryTime.isAfter(DateTime.now())) {
          return savedToken;
        }
      }

      // Token expired or missing scopes — refresh silently
      final googleUser = await _googleSignIn.signInSilently();
      if (googleUser == null) return null;

      final googleAuth = await googleUser.authentication;
      if (googleAuth.accessToken == null) return null;

      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update({
        'googleAccessToken': googleAuth.accessToken,
        'googleTokenExpiry': DateTime.now()
            .add(const Duration(hours: 1))
            .millisecondsSinceEpoch,
      });

      return googleAuth.accessToken;
    } catch (e) {
      debugPrint('Token refresh error: $e');
      return null;
    }
  }

  // ── LOGOUT ──
  Future<void> signOut() async {
    await _googleSignIn.signOut();
    await _auth.signOut();
    // StreamBuilder in main.dart automatically handles navigation
  }
}