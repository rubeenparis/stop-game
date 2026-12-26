/// Salas privadas: crear, entrar con el código y encontrar la mía.
library;

import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../dominio/enrutado.dart';
import '../dominio/modelos.dart';
import '../dominio/validacion.dart';
import 'errores.dart';
import 'mapeo.dart';
import 'rutas.dart';

const String mensajeYaEnSala =
    'Ya tienes una partida en marcha. Termínala o cancélala antes.';
const String mensajeSalaNoExiste = 'No hay ninguna sala con ese código.';
const String mensajeSalaCompleta = 'Esa sala ya está completa.';

class RepositorioSalas {
  RepositorioSalas(this._db, {Random? random})
      : _random = random ?? Random.secure();

  final FirebaseFirestore _db;
  final Random _random;

  Query<Map<String, dynamic>> _mias(String uid) =>
      _db.collection('salas').where('jugadores', arrayContains: uid);

  /// Con metadatos: D-043 usa `isFromCache` para detectar la conexión.
  Stream<QuerySnapshot<Map<String, dynamic>>> mias(String uid) =>
      _mias(uid).snapshots(includeMetadataChanges: true);

  static List<Partida> desdeConsulta(QuerySnapshot<Map<String, dynamic>> s) =>
      [for (final d in s.docs) partidaDesdeMapa(d.data(), codigo: d.id)];

  Future<void> _comprobarLibre(String uid) async {
    final s = await _mias(uid).get(const GetOptions(source: Source.server));
    final mia = miSala(desdeConsulta(s), uid);
    if (mia != null && mia.activa) throw const ErrorJuego(mensajeYaEnSala);
  }

  /// Si las reglas no dejan leer la sala, es que ya la ocupan otros dos.
  Future<bool> _ocupada(DocumentReference<Map<String, dynamic>> ref) async {
    try {
      await ref.get(const GetOptions(source: Source.server));
      return false;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return true;
      rethrow;
    }
  }

  /// Crea una sala y devuelve su código.
  Future<String> crear(String uid, int numRondas) => protegerFirestore(() async {
        if (!numRondasValido(numRondas)) {
          throw const ErrorJuego('Número de rondas no válido.');
        }
        await _comprobarLibre(uid);
        final datos = {
          ...partidaAMapa(Partida(
            estado: EstadoPartida.creada,
            creador: uid,
            jugadores: [uid],
            numRondas: numRondas,
          )),
          'creadaEn': FieldValue.serverTimestamp(),
        };
        // Si el código sorteado ya está en uso, se prueba con otro.
        for (var intento = 0; intento < 5; intento++) {
          final codigo = generarCodigo(_random);
          final ref = Rutas(_db, codigo).partida;
          if (await _ocupada(ref)) continue;
          final libre = await _db.runTransaction((tx) async {
            if ((await tx.get(ref)).exists) return false;
            tx.set(ref, datos);
            return true;
          });
          if (libre) return codigo;
        }
        throw const ErrorJuego(mensajeGenerico);
      });

  /// Entra en la sala con las últimas categorías que usó esta pareja.
  Future<void> unirse(String uid, String codigo) => protegerFirestore(() async {
        await _comprobarLibre(uid);
        final ref = Rutas(_db, codigo).partida;
        if (await _ocupada(ref)) throw const ErrorJuego(mensajeSalaCompleta);
        try {
          // El motivo se devuelve: lanzar dentro de la transacción puede
          // perder el tipo del error.
          final error = await _db.runTransaction<String?>((tx) async {
            final s = await tx.get(ref);
            if (!s.exists) return mensajeSalaNoExiste;
            final p = partidaDesdeMapa(s.data()!, codigo: codigo);
            if (p.estado != EstadoPartida.creada) return mensajeSalaCompleta;
            final previas =
                (await tx.get(Rutas.pareja(_db, p.creador, uid))).data();
            tx.update(ref, {
              'jugadores': [p.creador, uid],
              'estado': EstadoPartida.categorias.codigo,
              'categorias': previas?['categorias'] ?? <String>[],
            });
            return null;
          });
          if (error != null) throw ErrorJuego(error);
        } on FirebaseException catch (e) {
          if (e.code == 'permission-denied') {
            throw const ErrorJuego(mensajeSalaCompleta);
          }
          rethrow;
        }
      });
}
