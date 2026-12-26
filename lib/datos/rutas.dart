import 'package:cloud_firestore/cloud_firestore.dart';

/// Rutas de Firestore de una sala.
class Rutas {
  const Rutas(this.db, this.codigo);
  final FirebaseFirestore db;
  final String codigo;

  DocumentReference<Map<String, dynamic>> get partida =>
      db.collection('salas').doc(codigo);
  DocumentReference<Map<String, dynamic>> ronda(int n) =>
      partida.collection('rondas').doc('$n');
  DocumentReference<Map<String, dynamic>> respuestas(int n, String uid) =>
      ronda(n).collection('respuestas').doc(uid);

  /// Últimas categorías de una pareja, sea quien sea el que cree la sala.
  static DocumentReference<Map<String, dynamic>> pareja(
      FirebaseFirestore db, String a, String b) {
    final uids = [a, b]..sort();
    return db.collection('parejas').doc(uids.join('_'));
  }
}
