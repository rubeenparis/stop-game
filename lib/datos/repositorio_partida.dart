/// T-032: ciclo de vida de la partida de una sala (D-020, D-022 … D-025, D-031).
library;

import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show listEquals;

import '../dominio/letras.dart';
import '../dominio/modelos.dart';
import 'errores.dart';
import 'mapeo.dart';
import 'rutas.dart';

class RepositorioPartida {
  RepositorioPartida(FirebaseFirestore db, String codigo, {Random? random})
      : _r = Rutas(db, codigo),
        _db = db,
        _random = random ?? Random.secure();

  final FirebaseFirestore _db;
  final Rutas _r;
  final Random _random;

  static Partida? desdeInstantanea(DocumentSnapshot<Map<String, dynamic>> s) {
    final datos = s.data();
    return datos == null ? null : partidaDesdeMapa(datos, codigo: s.id);
  }

  Future<T> _proteger<T>(Future<T> Function() accion) =>
      protegerFirestore(accion);

  // ---------- Categorías (D-022) ----------

  Future<void> modificarCategorias(
    List<String> Function(List<String> actuales) cambio,
  ) =>
      _proteger(() async {
        await _db.runTransaction((tx) async {
          final p = desdeInstantanea(await tx.get(_r.partida));
          if (p == null || p.estado != EstadoPartida.categorias) return;
          final nuevas = cambio(List.of(p.categorias));
          if (listEquals(nuevas, p.categorias)) return;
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
            tx.set(Rutas.pareja(_db, uid, rival), {'categorias': p.categorias});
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
