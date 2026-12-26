/// T-033: ronda, respuestas, STOP y revisión (D-032 … D-034).
library;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../dominio/marcas.dart' as marcas;
import '../dominio/modelos.dart';
import '../dominio/normalizacion.dart';
import '../dominio/puntuacion.dart';
import '../dominio/validacion.dart';
import '../registro.dart';
import 'errores.dart';
import 'mapeo.dart';
import 'rutas.dart';

/// Resultado de pulsar STOP.
enum ResultadoStop { ganado, perdido }

class RepositorioRonda {
  RepositorioRonda(FirebaseFirestore db, String codigo)
      : _db = db,
        _r = Rutas(db, codigo);

  final FirebaseFirestore _db;
  final Rutas _r;

  Stream<Ronda?> ronda(int n) => _r.ronda(n).snapshots().map((s) {
        final d = s.data();
        return d == null ? null : rondaDesdeMapa(d);
      });

  Stream<List<String>> respuestas(int n, String uid, int numCategorias) =>
      _r.respuestas(n, uid).snapshots().map(
            (s) => respuestasDesdeMapa(s.data(), numCategorias),
          );

  /// Lectura puntual (para recuperar lo escrito al volver a la app).
  Future<List<String>> leerRespuestas(
          int n, String uid, int numCategorias) async =>
      respuestasDesdeMapa((await _r.respuestas(n, uid).get()).data(),
          numCategorias);

  /// D-032: escritura sin transacción; sin conexión queda en cola.
  Future<void> guardarRespuestas(int n, String uid, List<String> valores) =>
      _r.respuestas(n, uid).set({'valores': valores});

  /// D-033 / REQ-052 … REQ-055, REQ-058.
  Future<ResultadoStop> parar(
    int n,
    String uid,
    List<String> valores, {
    bool tiempoCumplido = false,
  }) async {
    if (!tiempoCumplido && !todasRellenas(valores)) {
      throw const ErrorJuego('Rellena todas las categorías antes del STOP.');
    }
    try {
      await guardarRespuestas(n, uid, valores)
          .timeout(const Duration(seconds: 8));
      return await _db.runTransaction<ResultadoStop>((tx) async {
        final ronda = await tx.get(_r.ronda(n));
        final partidaSnap = await tx.get(_r.partida);
        final r = ronda.data() == null ? null : rondaDesdeMapa(ronda.data()!);
        final pDatos = partidaSnap.data();
        if (r == null || pDatos == null || r.estado != EstadoRonda.jugando) {
          return ResultadoStop.perdido;
        }
        final p = partidaDesdeMapa(pDatos);
        final c = p.categorias.length;
        final rival = p.rivalDe(uid)!;
        final mias = respuestasDesdeMapa(
            (await tx.get(_r.respuestas(n, uid))).data(), c);
        final suyas = respuestasDesdeMapa(
            (await tx.get(_r.respuestas(n, rival))).data(), c);
        tx.update(_r.ronda(n), {
          'estado': EstadoRonda.revision.codigo,
          'paradaPor': uid,
          'paradaEn': FieldValue.serverTimestamp(),
          'igual': sugerirIguales(mias, suyas).map((e) => e.codigo).toList(),
        });
        tx.update(_r.partida, {'estadoRonda': EstadoRonda.revision.codigo});
        return ResultadoStop.ganado;
      });
    } on FirebaseException catch (e) {
      registrar('STOP: ${e.code}');
      // Si la ronda ya no está en juego, las reglas rechazan el guardado.
      if (e.code == 'permission-denied' && !await _sigueJugando(n)) {
        return ResultadoStop.perdido;
      }
      if (e.code == 'unavailable') throw const ErrorJuego(mensajeSinConexion);
      throw const ErrorJuego(mensajeGenerico);
    } on ErrorJuego {
      rethrow;
    } catch (e) {
      registrar('STOP: $e');
      throw const ErrorJuego(mensajeSinConexion);
    }
  }

  Future<bool> _sigueJugando(int n) async {
    try {
      final d = (await _r.ronda(n).get()).data();
      return d != null && rondaDesdeMapa(d).estado == EstadoRonda.jugando;
    } on FirebaseException {
      return true;
    }
  }

  // ---------- Revisión (D-034) ----------

  Future<void> _cambiarMarcas(
    int n,
    void Function(List<EstadoIgual> igual, Map<String, List<bool>> invalidas)
        cambio,
  ) async {
    try {
      await _db.runTransaction((tx) async {
        final s = await tx.get(_r.ronda(n));
        final d = s.data();
        if (d == null) return;
        final r = rondaDesdeMapa(d);
        if (r.estado != EstadoRonda.revision) return;
        final igual = List.of(r.igual);
        final invalidas = {
          for (final e in r.invalidas.entries) e.key: List.of(e.value),
        };
        cambio(igual, invalidas);
        tx.update(_r.ronda(n), {
          'igual': igual.map((e) => e.codigo).toList(),
          'invalidas': invalidas,
          'confirmados': {},
        });
      });
    } on FirebaseException catch (e) {
      registrar('Marcas: ${e.code}');
      throw const ErrorJuego(mensajeGenerico);
    }
  }

  /// Pulsar "=" en la categoría [i] (REQ-072, REQ-073).
  Future<void> alternarIgual(int n, int i) =>
      _cambiarMarcas(n, (igual, _) => igual[i] = marcas.alternarIgual(igual[i]));

  /// Descartar una sugerencia (REQ-072).
  Future<void> descartarSugerencia(int n, int i) => _cambiarMarcas(n,
      (igual, _) => igual[i] = EstadoIgual.descartado);

  /// Pulsar "✗" en la respuesta de [uid] en la categoría [i] (REQ-074).
  Future<void> alternarInvalida(int n, String uid, int i) =>
      _cambiarMarcas(n, (_, invalidas) {
        final lista = invalidas[uid];
        if (lista != null) lista[i] = !lista[i];
      });

  /// Añade un mensaje al chat de la revisión. Sin transacción: `arrayUnion`
  /// conserva los dos si se escriben a la vez.
  Future<void> enviarMensaje(int n, String uid, String texto) =>
      protegerFirestore(() => _r.ronda(n).update({
            'chat': FieldValue.arrayUnion([
              {
                'de': uid,
                'texto': texto.trim(),
                // Distingue dos mensajes iguales, que arrayUnion descartaría.
                'en': DateTime.now().millisecondsSinceEpoch,
              }
            ]),
          }));

  /// REQ-077, REQ-079, REQ-083, REQ-090.
  Future<void> confirmar(int n, String uid) async {
    try {
      await _db.runTransaction((tx) async {
        final rs = await tx.get(_r.ronda(n));
        final ps = await tx.get(_r.partida);
        if (rs.data() == null || ps.data() == null) return;
        final r = rondaDesdeMapa(rs.data()!);
        final p = partidaDesdeMapa(ps.data()!);
        if (r.estado != EstadoRonda.revision) return;
        final rival = p.rivalDe(uid)!;
        final c = p.categorias.length;
        final mias = respuestasDesdeMapa(
            (await tx.get(_r.respuestas(n, uid))).data(), c);
        final suyas = respuestasDesdeMapa(
            (await tx.get(_r.respuestas(n, rival))).data(), c);

        if (!r.haConfirmado(rival)) {
          tx.update(_r.ronda(n), {'confirmados.$uid': true});
          return;
        }
        final puntos = puntuar(
          respuestas: {uid: mias, rival: suyas},
          igual: r.igual,
          invalidas: r.invalidas,
        );
        final ultima = p.rondaActual >= p.numRondas;
        tx.update(_r.ronda(n), {
          'estado': EstadoRonda.cerrada.codigo,
          'confirmados': {uid: true, rival: true},
          'puntos': puntos,
          'chat': FieldValue.delete(),
        });
        tx.update(_r.partida, {
          'estadoRonda': EstadoRonda.cerrada.codigo,
          'marcador': {
            for (final j in p.jugadores) j: p.puntosDe(j) + sumar(puntos[j]!),
          },
          if (ultima) 'estado': EstadoPartida.terminada.codigo,
        });
      });
    } on FirebaseException catch (e) {
      registrar('Confirmar: ${e.code}');
      if (e.code == 'unavailable') throw const ErrorJuego(mensajeSinConexion);
      throw const ErrorJuego(mensajeGenerico);
    }
  }
}
