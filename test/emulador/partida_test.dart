@TestOn('browser')
@Timeout(Duration(seconds: 60))
library;

// T-030 … T-033 y T-050: dos jugadores reales (dos FirebaseApp) contra los
// emuladores de Auth y Firestore, con las reglas de producción.
// Se lanza con `npm run test:app` desde tests_reglas/.
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:stop/datos/errores.dart';
import 'package:stop/datos/mapeo.dart';
import 'package:stop/datos/repositorio_auth.dart';
import 'package:stop/datos/repositorio_jugadores.dart';
import 'package:stop/datos/repositorio_partida.dart';
import 'package:stop/datos/repositorio_ronda.dart';
import 'package:stop/dominio/modelos.dart';

const _opciones = FirebaseOptions(
  apiKey: 'demo',
  appId: '1:1:web:1',
  messagingSenderId: '1',
  projectId: 'demo-stop',
);

class _GoogleFalso extends Fake implements GoogleSignIn {}

class Jugador {
  Jugador(this.db, this.auth, this.uid)
      : partida = RepositorioPartida(db, random: Random(uid.hashCode)),
        ronda = RepositorioRonda(db),
        jugadores = RepositorioJugadores(db),
        acceso = RepositorioAuth(auth, db, _GoogleFalso());
  final FirebaseFirestore db;
  final FirebaseAuth auth;
  final String uid;
  final RepositorioPartida partida;
  final RepositorioRonda ronda;
  final RepositorioJugadores jugadores;
  final RepositorioAuth acceso;

  static Future<Jugador> entrar(String nombre) async {
    final app = await Firebase.initializeApp(name: nombre, options: _opciones);
    final auth = FirebaseAuth.instanceFor(app: app);
    await auth.useAuthEmulator('127.0.0.1', 9099);
    final db = FirebaseFirestore.instanceFor(app: app);
    db.useFirestoreEmulator('127.0.0.1', 8080);
    final cred = await auth.signInWithCredential(GoogleAuthProvider.credential(
      idToken: '{"sub":"$nombre","email":"$nombre@test.invalid",'
          '"email_verified":true}',
    ));
    return Jugador(db, auth, cred.user!.uid);
  }

  Future<Partida?> leerPartida() async => RepositorioPartida.desdeInstantanea(
      await db.doc('partidas/actual').get(const GetOptions(source: Source.server)));
  Future<Ronda> leerRonda(int n) async => rondaDesdeMapa((await db
          .doc('partidas/actual/rondas/$n')
          .get(const GetOptions(source: Source.server)))
      .data()!);
}

void main() {
  late Jugador a, b, x;

  setUpAll(() async {
    a = await Jugador.entrar('a');
    b = await Jugador.entrar('b');
    x = await Jugador.entrar('x');
  });

  Future<void> limpiar() async {
    final p = await a.leerPartida();
    if (p == null) return;
    await (p.creador == a.uid ? a : b).partida.cancelar(p.creador);
    await a.partida.salir(a.uid);
    await b.partida.salir(b.uid);
  }

  setUp(limpiar);
  tearDownAll(limpiar);

  Future<void> empezar({int rondas = 2}) async {
    await a.partida.crear(a.uid, rondas, ['País', 'Fruta']);
    await b.partida.unirse(b.uid);
    await a.partida.pulsarListo(a.uid);
    await b.partida.pulsarListo(b.uid);
  }

  Future<void> cerrar(int n) async {
    await a.ronda.confirmar(n, a.uid);
    await b.ronda.confirmar(n, b.uid);
  }

  test('acceso: la lista blanca decide', () async {
    expect(await a.acceso.estaAutorizado(), isTrue);
    expect(await x.acceso.estaAutorizado(), isFalse);
    await expectLater(
        x.partida.crear(x.uid, 3, ['País']), throwsA(isA<ErrorJuego>()));
  });

  test('apodo inicial, cambio y lectura por el otro', () async {
    await a.jugadores.asegurarApodo(a.uid, 'Ana Pérez');
    await a.jugadores.guardarApodo(a.uid, ' Anita ');
    await a.jugadores.asegurarApodo(a.uid, 'Ana Pérez');
    expect((await b.jugadores.apodos().first)[a.uid], 'Anita');
  });

  test('partida completa de 2 rondas y borrado al salir los dos', () async {
    await empezar();
    var p = (await b.leerPartida())!;
    expect(p.estado, EstadoPartida.enCurso);
    expect(await a.jugadores.ultimasCategorias(), ['País', 'Fruta']);

    await b.ronda.guardarRespuestas(1, b.uid, ['malaga', '']);
    expect(await a.ronda.parar(1, a.uid, ['Málaga', 'Mango']),
        ResultadoStop.ganado);
    var r = await b.leerRonda(1);
    expect(r.paradaPor, a.uid);
    expect(r.igual, [EstadoIgual.sugerido, EstadoIgual.no]);

    // REQ-077: cambiar una marca anula la confirmación.
    await a.ronda.confirmar(1, a.uid);
    await b.ronda.alternarInvalida(1, a.uid, 1);
    r = await a.leerRonda(1);
    expect(r.haConfirmado(a.uid), isFalse);
    expect(r.esInvalida(a.uid, 1), isTrue);
    await b.ronda.alternarInvalida(1, a.uid, 1);
    await cerrar(1);
    p = (await a.leerPartida())!;
    expect(p.marcador, {a.uid: 15, b.uid: 5});
    expect(p.estadoRonda, EstadoRonda.cerrada);

    await a.partida.pulsarListo(a.uid);
    await b.partida.pulsarListo(b.uid);
    p = (await a.leerPartida())!;
    expect(p.letrasUsadas.toSet().length, 2);
    expect(await b.ronda.parar(2, b.uid, ['x', 'y']), ResultadoStop.ganado);
    await cerrar(2);
    p = (await a.leerPartida())!;
    expect(p.estado, EstadoPartida.terminada);
    expect(p.marcador, {a.uid: 15, b.uid: 25});

    await a.partida.salir(a.uid);
    expect(await a.leerPartida(), isNotNull);
    await b.partida.salir(b.uid);
    expect(await a.leerPartida(), isNull);
    expect(
        (await a.db.collection('partidas/actual/rondas').get(
                const GetOptions(source: Source.server)))
            .docs,
        isEmpty);
  });

  test('crear a la vez: una sola partida', () async {
    final r = await Future.wait([
      for (final j in [a, b])
        j.partida
            .crear(j.uid, 3, ['País'])
            .then((_) => true, onError: (_) => false),
    ]);
    expect(r.where((ok) => ok).length, 1);
  });

  test('los dos Listo a la vez: una sola letra', () async {
    for (var i = 0; i < 5; i++) {
      await limpiar();
      await a.partida.crear(a.uid, 3, ['País']);
      await b.partida.unirse(b.uid);
      await Future.wait(
          [a.partida.pulsarListo(a.uid), b.partida.pulsarListo(b.uid)]);
      final p = (await a.leerPartida())!;
      expect(p.rondaActual, 1);
      expect(p.letrasUsadas, [(await b.leerRonda(1)).letra]);
    }
  });

  test('STOP a la vez: un solo ganador', () async {
    for (var i = 0; i < 5; i++) {
      await limpiar();
      await empezar();
      final r = await Future.wait([
        a.ronda.parar(1, a.uid, ['m', 'n']),
        b.ronda.parar(1, b.uid, ['o', 'p']),
      ]);
      expect(r.where((x) => x == ResultadoStop.ganado).length, 1);
      final ganador = r[0] == ResultadoStop.ganado ? a.uid : b.uid;
      expect((await a.leerRonda(1)).paradaPor, ganador);
    }
  });

  test('respuesta tardía rechazada: cuenta lo guardado', () async {
    await empezar();
    await b.ronda.guardarRespuestas(1, b.uid, ['antes', '']);
    await a.ronda.parar(1, a.uid, ['m', 'n']);
    await expectLater(b.ronda.guardarRespuestas(1, b.uid, ['tarde', 'tarde']),
        throwsA(isA<FirebaseException>()));
    expect(await a.ronda.leerRespuestas(1, b.uid, 2), ['antes', '']);
  });

  test('STOP con vacías: rechazado antes de 10 s, aceptado después', () async {
    await empezar();
    await expectLater(a.ronda.parar(1, a.uid, ['m', '']),
        throwsA(isA<ErrorJuego>()));
    await expectLater(a.ronda.parar(1, a.uid, ['m', ''], tiempoCumplido: true),
        throwsA(isA<ErrorJuego>()));
    await Future<void>.delayed(const Duration(seconds: 11));
    expect(await a.ronda.parar(1, a.uid, ['m', ''], tiempoCumplido: true),
        ResultadoStop.ganado);
    await cerrar(1);
    expect((await a.leerPartida())!.marcador, {a.uid: 10, b.uid: 0});
  });

  test('confirmar a la vez: la ronda se cierra y puntúa una vez', () async {
    for (var i = 0; i < 5; i++) {
      await limpiar();
      await empezar();
      await b.ronda.guardarRespuestas(1, b.uid, ['q', 'r']);
      await a.ronda.parar(1, a.uid, ['m', 'n']);
      await Future.wait(
          [a.ronda.confirmar(1, a.uid), b.ronda.confirmar(1, b.uid)]);
      final p = (await a.leerPartida())!;
      expect(p.estadoRonda, EstadoRonda.cerrada);
      expect(p.marcador, {a.uid: 20, b.uid: 20});
    }
  });

  test('categorías editadas a la vez: no se pierde ninguna', () async {
    await a.partida.crear(a.uid, 3, []);
    await b.partida.unirse(b.uid);
    await Future.wait([
      a.partida.modificarCategorias((l) => l..add('A')),
      b.partida.modificarCategorias((l) => l..add('B')),
    ]);
    expect((await a.leerPartida())!.categorias.toSet(), {'A', 'B'});
  });

  test('cancelar en curso: aviso para el otro y después se borra', () async {
    await empezar();
    await b.partida.cancelar(b.uid);
    final p = (await a.leerPartida())!;
    expect(p.estado, EstadoPartida.cancelada);
    expect(p.canceladaPor, b.uid);
    await a.partida.salir(a.uid);
    expect(await a.leerPartida(), isNull);
  });

  test('crear otra limpia una cancelada que nadie cerró', () async {
    await empezar();
    await b.partida.cancelar(b.uid);
    await b.partida.crear(b.uid, 4, ['Color']);
    final p = (await a.leerPartida())!;
    expect(p.estado, EstadoPartida.creada);
    expect(p.numRondas, 4);
  });
}
