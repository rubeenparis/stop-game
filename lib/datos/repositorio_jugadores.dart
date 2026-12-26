/// T-031: apodos (REQ-008, REQ-009) y últimas categorías (REQ-025).
library;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../dominio/validacion.dart';
import 'errores.dart';

class RepositorioJugadores {
  RepositorioJugadores(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _jugadores =>
      _db.collection('jugadores');

  /// uid → apodo de todos los jugadores.
  Stream<Map<String, String>> apodos() => _jugadores.snapshots().map(
        (s) => {
          for (final d in s.docs) d.id: (d.data()['apodo'] as String?) ?? '',
        },
      );

  Future<void> guardarApodo(String uid, String apodo) async {
    final error = validarApodo(apodo);
    if (error != null) throw ErrorJuego(error);
    await _jugadores.doc(uid).set({'apodo': apodo.trim()});
  }

  /// Si el jugador no tiene apodo, le pone el nombre de pila de Google.
  Future<void> asegurarApodo(String uid, String? nombreGoogle) async {
    final doc = await _jugadores.doc(uid).get();
    if (doc.exists) return;
    await _jugadores.doc(uid).set({'apodo': apodoInicial(nombreGoogle)});
  }

  Future<List<String>> ultimasCategorias() async {
    try {
      final doc = await _db.doc('compartido/ultimasCategorias').get();
      final lista = doc.data()?['categorias'];
      return lista is List ? lista.cast<String>() : const [];
    } on FirebaseException {
      return const [];
    }
  }
}
