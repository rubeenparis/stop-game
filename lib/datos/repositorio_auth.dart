/// T-030 / D-041: acceso con Google y comprobación de la lista blanca.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../registro.dart';
import 'errores.dart';

const String mensajeNoAutorizada = 'Esta cuenta no está autorizada';

class RepositorioAuth {
  RepositorioAuth(this._auth, this._db, this._google);

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final GoogleSignIn _google;
  Future<void>? _inicializado;

  Stream<User?> cambios() => _auth.authStateChanges();
  User? get usuario => _auth.currentUser;

  Future<void> _inicializar() => _inicializado ??= _google.initialize();

  /// REQ-001 … REQ-003, REQ-005. Lanza [ErrorJuego] con un mensaje legible.
  Future<void> entrar() async {
    try {
      await _inicializar();
      final cuenta = await _google.authenticate();
      final idToken = cuenta.authentication.idToken;
      if (idToken == null) throw const ErrorJuego(mensajeGenerico);
      await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
    } on GoogleSignInException catch (e) {
      registrar('Google Sign-In: ${e.code}');
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        throw const ErrorJuego('Has cancelado el inicio de sesión.');
      }
      throw const ErrorJuego(
          'No se pudo iniciar sesión con Google. Inténtalo de nuevo.');
    } on FirebaseAuthException catch (e) {
      registrar('FirebaseAuth: ${e.code}');
      // Registro de cuentas nuevas desactivado en la consola de Firebase.
      if (e.code == 'admin-restricted-operation') {
        await salir();
        throw const ErrorJuego(mensajeNoAutorizada);
      }
      throw const ErrorJuego(
          'No se pudo iniciar sesión. Comprueba la conexión e inténtalo de nuevo.');
    }

    if (!await estaAutorizado()) {
      await salir();
      throw const ErrorJuego(mensajeNoAutorizada);
    }
  }

  /// Lee `config/acceso`: solo es legible para cuentas de la lista blanca.
  /// Sin conexión se da por buena la sesión guardada (REQ-004): las reglas
  /// siguen protegiendo los datos.
  Future<bool> estaAutorizado() async {
    try {
      await _db.doc('config/acceso').get();
      return true;
    } on FirebaseException catch (e) {
      registrar('Comprobación de acceso: ${e.code}');
      if (e.code == 'permission-denied') return false;
      return true;
    }
  }

  /// REQ-007.
  Future<void> salir() async {
    await _auth.signOut();
    try {
      await _inicializar();
      await _google.signOut();
    } catch (e) {
      registrar('Google signOut: $e');
    }
  }
}
