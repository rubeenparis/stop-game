/// Providers de Riverpod: une repositorios y pantallas (T-040).
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../datos/repositorio_auth.dart';
import '../datos/repositorio_jugadores.dart';
import '../datos/repositorio_partida.dart';
import '../datos/repositorio_ronda.dart';
import '../datos/repositorio_salas.dart';
import '../dominio/enrutado.dart';
import '../dominio/modelos.dart';
import 'conexion.dart';

final firestoreProvider =
    Provider<FirebaseFirestore>((ref) => FirebaseFirestore.instance);
final firebaseAuthProvider =
    Provider<FirebaseAuth>((ref) => FirebaseAuth.instance);

final repoAuthProvider = Provider<RepositorioAuth>((ref) => RepositorioAuth(
      ref.watch(firebaseAuthProvider),
      ref.watch(firestoreProvider),
      GoogleSignIn.instance,
    ));
final repoJugadoresProvider = Provider<RepositorioJugadores>(
    (ref) => RepositorioJugadores(ref.watch(firestoreProvider)));
final repoSalasProvider = Provider<RepositorioSalas>(
    (ref) => RepositorioSalas(ref.watch(firestoreProvider)));

/// Código de mi sala ('' si no estoy en ninguna).
final codigoSalaProvider = Provider<String>((ref) =>
    ref.watch(partidaProvider.select((p) => p.value?.codigo ?? '')));

/// Repositorios de mi sala: solo se usan estando en una.
final repoPartidaProvider = Provider<RepositorioPartida>((ref) =>
    RepositorioPartida(
        ref.watch(firestoreProvider), ref.watch(codigoSalaProvider)));
final repoRondaProvider = Provider<RepositorioRonda>((ref) => RepositorioRonda(
    ref.watch(firestoreProvider), ref.watch(codigoSalaProvider)));

/// Usuario autorizado con sesión, o null (REQ-002 … REQ-004).
final usuarioProvider = StreamProvider<User?>((ref) {
  final repo = ref.watch(repoAuthProvider);
  return repo.cambios().asyncMap((u) async {
    if (u == null) return null;
    if (!await repo.estaAutorizado()) {
      await repo.salir();
      return null;
    }
    unawaited(ref
        .read(repoJugadoresProvider)
        .asegurarApodo(u.uid, u.displayName)
        .catchError((_) {}));
    return u;
  });
});

/// uid del usuario actual (solo se usa con sesión).
final uidProvider = Provider<String>(
    (ref) => ref.watch(usuarioProvider).value?.uid ?? '');

final salasSnapProvider =
    StreamProvider<QuerySnapshot<Map<String, dynamic>>>((ref) {
  // Sin sesión las reglas deniegan la lectura: el listener se rehace al entrar.
  final uid = ref.watch(uidProvider);
  if (uid.isEmpty) return const Stream.empty();
  return ref.watch(repoSalasProvider).mias(uid);
});

/// La partida de mi sala, o null si no estoy en ninguna.
final partidaProvider = Provider<AsyncValue<Partida?>>((ref) {
  final yo = ref.watch(uidProvider);
  return ref
      .watch(salasSnapProvider)
      .whenData((s) => miSala(RepositorioSalas.desdeConsulta(s), yo));
});

final apodosProvider = StreamProvider<Map<String, String>>((ref) {
  if (ref.watch(uidProvider).isEmpty) return const Stream.empty();
  return ref.watch(repoJugadoresProvider).apodos();
});

/// Apodo de un uid, con un valor por defecto mientras carga.
final apodoProvider = Provider.family<String, String?>((ref, uid) {
  if (uid == null) return 'el otro jugador';
  final apodo = ref.watch(apodosProvider).value?[uid];
  return (apodo == null || apodo.isEmpty) ? 'Jugador' : apodo;
});

/// La caché puede devolver primero una ronda antigua si se repite el código de
/// una sala: se descarta si su
/// letra no es la que dice la partida actual.
final rondaProvider =
    StreamProvider.autoDispose.family<Ronda?, int>((ref, n) {
  final letra = ref.watch(partidaProvider.select((p) => p.value?.letraDe(n)));
  return ref
      .watch(repoRondaProvider)
      .ronda(n)
      .where((r) => r == null || letra == null || r.letra == letra);
});

final respuestasProvider =
    StreamProvider.autoDispose.family<List<String>, (int, String, int)>(
        (ref, clave) {
  final (n, uid, c) = clave;
  return ref.watch(repoRondaProvider).respuestas(n, uid, c);
});

/// D-043: true si hay conexión con el servidor.
final conexionProvider = NotifierProvider<ConexionNotifier, bool>(
    ConexionNotifier.new);

class ConexionNotifier extends Notifier<bool> {
  @override
  bool build() {
    final evaluador = EvaluadorConexion(alCambiar: (v) => state = v);
    final sub = Connectivity().onConnectivityChanged.listen((r) =>
        evaluador.red(r.any((c) => c != ConnectivityResult.none)));
    ref.listen(salasSnapProvider, (_, siguiente) {
      final snap = siguiente.value;
      if (snap != null) evaluador.desdeCache(snap.metadata.isFromCache);
    });
    ref.onDispose(() {
      sub.cancel();
      evaluador.dispose();
    });
    return true;
  }
}
