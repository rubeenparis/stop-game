/// T-032: ciclo de vida de la partida (D-020, D-022 … D-025, D-031).
library;

import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../dominio/letras.dart';
import '../dominio/modelos.dart';
import '../dominio/validacion.dart';
import '../registro.dart';
import 'errores.dart';
import 'mapeo.dart';
import 'rutas.dart';

class RepositorioPartida {
  RepositorioPartida(FirebaseFirestore db, {Random? random})
      : _r = Rutas(db),
        _db = db,
        _random = random ?? Random.secure();

  final FirebaseFirestore _db;
  final Rutas _r;
  final Random _random;

  /// Instantánea con metadatos (D-043 usa `isFromCache`).
  Stream<DocumentSnapshot<Map<String, dynamic>>> instantaneas() =>
      _r.partida.snapshots(includeMetadataChanges: true);

  static Partida? desdeInstantanea(DocumentSnapshot<Map<String, dynamic>> s) {
    final datos = s.data();
    return datos == null ? null : partidaDesdeMapa(datos);
  }

  Future<T> _proteger<T>(Future<T> Function() accion) async {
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

  // ---------- Crear y unirse ----------

  /// REQ-011, REQ-012, REQ-025, D-025 (limpieza previa).
  Future<void> crear(String uid, int numRondas, List<String> categorias) =>
      _proteger(() async {
        if (!numRondasValido(numRondas)) {
          throw const ErrorJuego('Número de rondas no válido.');
        }
        final previa = await _r.partida.get(const GetOptions(source: Source.server));
        final p = desdeInstantanea(previa);
        if (p != null) {
          if (p.activa) throw const ErrorJuego('Ya hay una partida activa.');
          await borrarTodo(p, incluirPartida: true);
        }
        final nueva = Partida(
          estado: EstadoPartida.creada,
          creador: uid,
          jugadores: [uid],
          numRondas: numRondas,
          categorias: categorias.length > 12 ? categorias.sublist(0, 12) : categorias,
        );
        await _db.runTransaction((tx) async {
          final s = await tx.get(_r.partida);
          if (s.exists) throw const ErrorJuego('Ya hay una partida activa.');
          tx.set(_r.partida, {
            ...partidaAMapa(nueva),
            'creadaEn': FieldValue.serverTimestamp(),
          });
        });
      });

  /// REQ-013, REQ-015.
  Future<void> unirse(String uid) => _proteger(() async {
        await _db.runTransaction((tx) async {
          final p = desdeInstantanea(await tx.get(_r.partida));
          if (p == null || p.estado != EstadoPartida.creada) {
            throw const ErrorJuego('La partida ya no está disponible.');
          }
          if (p.creador == uid) return;
          tx.update(_r.partida, {
            'jugadores': [p.creador, uid],
            'estado': EstadoPartida.categorias.codigo,
          });
        });
      });

  // ---------- Categorías (D-022) ----------

  Future<void> modificarCategorias(
    List<String> Function(List<String> actuales) cambio,
  ) =>
      _proteger(() async {
        await _db.runTransaction((tx) async {
          final p = desdeInstantanea(await tx.get(_r.partida));
          if (p == null || p.estado != EstadoPartida.categorias) return;
          final nuevas = cambio(List.of(p.categorias));
          tx.update(_r.partida, {'categorias': nuevas, 'listos': {}});
        });
      });

  // ---------- Listo y sorteo (D-031) ----------

  /// REQ-035: el segundo "Listo" sortea la letra y empieza la ronda.
  Future<void> pulsarListo(String uid) => _proteger(() async {
        await _db.runTransaction((tx) async {
          final p = desdeInstantanea(await tx.get(_r.partida));
          if (p == null || !_entreRondas(p)) return;
          final rival = p.rivalDe(uid);
          if (rival == null || !p.estaListo(rival)) {
            tx.update(_r.partida, {'listos.$uid': true});
            return;
          }
          final n = p.rondaActual + 1;
          final c = p.categorias.length;
          final letra = sortearLetra(p.letrasUsadas, _random);
          final ronda = Ronda(
            numero: n,
            letra: letra,
            estado: EstadoRonda.jugando,
            igual: List.filled(c, EstadoIgual.no),
            invalidas: {
              for (final j in p.jugadores) j: List.filled(c, false),
            },
          );
          tx.set(_r.ronda(n), {
            ...rondaAMapa(ronda),
            'inicio': FieldValue.serverTimestamp(),
            'paradaEn': null,
          });
          tx.update(_r.partida, {
            'rondaActual': n,
            'estadoRonda': EstadoRonda.jugando.codigo,
            'estado': EstadoPartida.enCurso.codigo,
            'listos': {},
            'letrasUsadas': [...p.letrasUsadas, letra],
          });
          if (n == 1) {
            tx.set(_r.ultimasCategorias, {'categorias': p.categorias});
          }
        });
      });

  Future<void> retirarListo(String uid) => _proteger(() async {
        await _db.runTransaction((tx) async {
          final p = desdeInstantanea(await tx.get(_r.partida));
          if (p == null || !_entreRondas(p) || !p.estaListo(uid)) return;
          tx.update(_r.partida, {'listos.$uid': false});
        });
      });

  bool _entreRondas(Partida p) =>
      p.estado == EstadoPartida.categorias ||
      (p.estado == EstadoPartida.enCurso &&
          p.estadoRonda == EstadoRonda.cerrada);

  // ---------- Cancelar, salir y borrar (D-023, D-025) ----------

  /// REQ-016, REQ-017.
  Future<void> cancelar(String uid) => _proteger(() async {
        final p = desdeInstantanea(
            await _r.partida.get(const GetOptions(source: Source.server)));
        if (p == null || !p.activa) return;
        if (p.estado == EstadoPartida.creada) {
          await _r.partida.delete();
          return;
        }
        await _r.partida.update({
          'estado': EstadoPartida.cancelada.codigo,
          'canceladaPor': uid,
          'salidos': {uid: true},
        });
        await borrarTodo(p, incluirPartida: false);
      });

  /// Salir de la pantalla final o del aviso: el segundo en salir borra todo.
  Future<void> salir(String uid) => _proteger(() async {
        final resultado = await _db.runTransaction<Partida?>((tx) async {
          final p = desdeInstantanea(await tx.get(_r.partida));
          if (p == null || p.activa || p.haSalido(uid)) return null;
          tx.update(_r.partida, {'salidos.$uid': true});
          final rival = p.rivalDe(uid);
          final todos = rival == null || p.haSalido(rival);
          return todos ? p : null;
        });
        if (resultado != null) {
          await borrarTodo(resultado, incluirPartida: true);
        }
      });

  /// Borra rondas y respuestas (y la partida si [incluirPartida]).
  /// Una partida tiene como mucho 22 × 3 + 1 documentos: cabe en un lote.
  Future<void> borrarTodo(Partida p, {required bool incluirPartida}) async {
    final lote = _db.batch();
    for (var n = 1; n <= p.rondaActual; n++) {
      for (final j in p.jugadores) {
        lote.delete(_r.respuestas(n, j));
      }
      lote.delete(_r.ronda(n));
    }
    if (incluirPartida) lote.delete(_r.partida);
    await lote.commit();
  }
}
