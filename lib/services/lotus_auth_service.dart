import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../firebase_options.dart';

/// Bootstraps Firebase safely when `firebase_options.dart` has real keys,
/// and falls back cleanly to Local Mode before `flutterfire configure` is run.
class LotusFirebaseBootstrap {
  LotusFirebaseBootstrap._();

  static bool _isConfigured = false;
  static bool get isConfigured => _isConfigured;

  static Future<bool> initialize() async {
    try {
      final options = DefaultFirebaseOptions.currentPlatform;
      if (options.apiKey == 'REPLACE_WITH_FLUTTERFIRE_CONFIGURE' ||
          options.apiKey.isEmpty) {
        _isConfigured = false;
        return false;
      }

      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: options);
      }
      _isConfigured = true;
      return true;
    } catch (_) {
      _isConfigured = false;
      return false;
    }
  }
}

/// Clean wrapper around FirebaseAuth + `users/{uid}` document creation
/// with user-friendly Portuguese error messages.
class LotusAuthService {
  LotusAuthService({
    this.auth,
    this.firestore,
  });

  final FirebaseAuth? auth;
  final FirebaseFirestore? firestore;

  FirebaseAuth get _firebaseAuth => auth ?? FirebaseAuth.instance;
  FirebaseFirestore get _firebaseFirestore =>
      firestore ?? FirebaseFirestore.instance;

  bool get isCloudAvailable => LotusFirebaseBootstrap.isConfigured;

  User? get currentUser => isCloudAvailable ? _firebaseAuth.currentUser : null;

  Stream<User?> authStateChanges() {
    if (!isCloudAvailable) {
      return Stream<User?>.value(null);
    }
    return _firebaseAuth.authStateChanges();
  }

  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) async {
    return _firebaseAuth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<UserCredential> signUpWithEmail({
    required String name,
    required String email,
    required String password,
  }) async {
    final cred = await _firebaseAuth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = cred.user;
    if (user != null) {
      final cleanName = name.trim();
      if (cleanName.isNotEmpty) {
        await user.updateDisplayName(cleanName);
      }
      await _firebaseFirestore.collection('users').doc(user.uid).set(
        <String, dynamic>{
          'uid': user.uid,
          'email': user.email ?? email.trim(),
          'display_name': cleanName.isEmpty ? 'Você' : cleanName,
          'created_time': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
    }
    return cred;
  }

  Future<void> sendPasswordReset(String email) async {
    await _firebaseAuth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> signOut() async {
    if (!isCloudAvailable) return;
    await _firebaseAuth.signOut();
  }

  static String friendlyError(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'invalid-email':
          return 'Informe um e-mail válido.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'E-mail ou senha incorretos.';
        case 'email-already-in-use':
          return 'Este e-mail já está cadastrado. Tente entrar.';
        case 'weak-password':
          return 'Use uma senha mais forte (mínimo 6 caracteres).';
        case 'too-many-requests':
          return 'Muitas tentativas. Aguarde um momento e tente novamente.';
        case 'network-request-failed':
          return 'Sem conexão com a internet.';
        default:
          return error.message ?? 'Erro ao autenticar. Tente novamente.';
      }
    }
    return 'Não foi possível concluir a autenticação.';
  }
}
