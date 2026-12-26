/// Errores y su traducción a mensajes para el jugador.
library;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../registro.dart';

/// Error con un mensaje en español apto para mostrar al usuario (REQ-005).
class ErrorJuego implements Exception {
  const ErrorJuego(this.mensaje);
  final String mensaje;

  @override
  String toString() => mensaje;
}

const String mensajeSinConexion =
    'No hay conexión con el servidor. Inténtalo cuando vuelva la conexión.';
const String mensajeGenerico = 'Algo ha fallado. Inténtalo de nuevo.';

/// Ejecuta una operación de Firestore y traduce sus errores.
Future<T> protegerFirestore<T>(Future<T> Function() accion) async {
  try {
    return await accion();
  } on ErrorJuego {
    rethrow;
  } on FirebaseException catch (e) {
    registrar('Firestore: ${e.code}');
    if (e.code == 'unavailable') throw const ErrorJuego(mensajeSinConexion);
    throw const ErrorJuego(mensajeGenerico);
  }
}
