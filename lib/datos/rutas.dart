import 'package:cloud_firestore/cloud_firestore.dart';

/// Rutas de Firestore (D-010).
class Rutas {
  const Rutas(this.db);
  final FirebaseFirestore db;

  DocumentReference<Map<String, dynamic>> get partida =>
      db.doc('partidas/actual');
  DocumentReference<Map<String, dynamic>> ronda(int n) =>
      db.doc('partidas/actual/rondas/$n');
  DocumentReference<Map<String, dynamic>> respuestas(int n, String uid) =>
      db.doc('partidas/actual/rondas/$n/respuestas/$uid');
  DocumentReference<Map<String, dynamic>> get ultimasCategorias =>
      db.doc('compartido/ultimasCategorias');
}
