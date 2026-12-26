@TestOn('browser')
@Timeout(Duration(seconds: 60))
library;

// T-030 … T-033 y T-050: dos jugadores reales (dos FirebaseApp) contra los
// emuladores de Auth y Firestore, con las reglas de producción.
// Se lanza con `npm run test:app` desde tests_reglas/.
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
import 'package:stop/datos/repositorio_salas.dart';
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
      : salas = RepositorioSalas(db),
        jugadores = RepositorioJugadores(db),
        acceso = RepositorioAuth(auth, db, _GoogleFalso());
  final FirebaseFirestore db;
  final FirebaseAuth auth;
  final String uid;
  final RepositorioSalas salas;
  final RepositorioJugadores jugadores;
  final RepositorioAuth acceso;
  String codigo = '';
  RepositorioPartida get partida => RepositorioPartida(db, codigo);
  RepositorioRonda get ronda => RepositorioRonda(db, codigo);

  Future<List<Partida>> misSalas() async =>
      RepositorioSalas.desdeConsulta(await db
          .collection('salas')
          .where('jugadores', arrayContains: uid)
          .get(const GetOptions(source: Source.server)));

  Future<void> crear(int rondas) async =>
      codigo = await salas.crear(uid, rondas);

  Future<void> unirseA(Jugador otro) async {
    await salas.unirse(uid, otro.codigo);
    codigo = otro.codigo;
  }

  Future<void> limpiar() async {
    for (final s in await misSalas()) {
      codigo = s.codigo;
      if (s.activa) await partida.cancelar(uid);
      await partida.salir(uid);
    }
  }

  static Future<Jugador> entrar(String nombre) async {
    final app = await Firebase.initializeApp(name: nombre, options: _opciones);
    final auth = FirebaseAuth.instanceFor(app: app);
    await auth.useAuthEmulator('127.0.0.1', 9099);
    final db = FirebaseFirestore.instanceFor(app: app);
    // Chrome admite 6 conexiones por host: cada jugador usa uno propio.
    db.useFirestoreEmulator('$nombre.localhost', 8080);
    final cred = await auth.signInWithCredential(GoogleAuthProvider.credential(
      idToken: '{"sub":"$nombre","email":"$nombre@test.invalid",'
          '"email_verified":true}',
    ));
    return Jugador(db, auth, cred.user!.uid);
  }

  Future<Partida?> leerPartida() async {
    for (final s in await misSalas()) {
      if (s.codigo == codigo) return s;
    }
    return null;
  }

  Future<Ronda> leerRonda(int n) async => rondaDesdeMapa((await db
          .doc('salas/$codigo/rondas/$n')
          .get(const GetOptions(source: Source.server)))
      .data()!);
}

void main() {
  late Jugador a, b, c, d, e, f, x;

  setUpAll(() async {
    a = await Jugador.entrar('a');
    b = await Jugador.entrar('b');
    c = await Jugador.entrar('c');
    d = await Jugador.entrar('d');
    e = await Jugador.entrar('e');
    f = await Jugador.entrar('f');
    x = await Jugador.entrar('x');
  });

  Future<void> limpiar() async {
    for (final j in [a, b, c, d, e, f]) {
      await j.limpiar();
    }
  }

  setUp(limpiar);
  tearDownAll(limpiar);

  Future<void> preparar(Jugador a, Jugador b, {int rondas = 2}) async {
    await a.crear(rondas);
    await b.unirseA(a);
    await a.partida.modificarCategorias((_) => ['País', 'Fruta']);
  }

  Future<void> empezar() async {
    await preparar(a, b);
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
        x.crear(3), throwsA(isA<ErrorJuego>()));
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
    // La próxima sala de esta pareja recupera sus categorías, la cree quien la cree.
    await b.crear(3);
    expect((await b.leerPartida())!.categorias, isEmpty);
    await a.unirseA(b);
    expect((await a.leerPartida())!.categorias, ['País', 'Fruta']);
  });

  test('chat: llega en vivo, no se pierde nada y se borra al cerrar', () async {
    await empezar();
    await a.ronda.parar(1, a.uid, ['m', 'n']);
    final enVivo = b.ronda.ronda(1).firstWhere((r) => r!.chat.length == 4);
    // A la vez, con un texto repetido y otra pareja que no puede entrar.
    await Future.wait([
      a.ronda.enviarMensaje(1, a.uid, ' eso no existe '),
      b.ronda.enviarMensaje(1, b.uid, 'sí existe'),
    ]);
    await a.ronda.enviarMensaje(1, a.uid, 'no');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await a.ronda.enviarMensaje(1, a.uid, 'no');
    final r = (await enVivo.timeout(const Duration(seconds: 10)))!;
    expect(r.chat.map((m) => m.texto).toSet(),
        {'eso no existe', 'sí existe', 'no'});
    c.codigo = a.codigo;
    await expectLater(c.ronda.enviarMensaje(1, c.uid, 'hola'),
        throwsA(isA<ErrorJuego>()));

    // Marcar y confirmar conservan el chat; cerrar la ronda lo borra.
    await b.ronda.alternarInvalida(1, a.uid, 0);
    await a.ronda.confirmar(1, a.uid);
    expect((await b.leerRonda(1)).chat.length, 4);
    await b.ronda.confirmar(1, b.uid);
    final cruda = await a.db
        .doc('salas/${a.codigo}/rondas/1')
        .get(const GetOptions(source: Source.server));
    expect(cruda.data()!['estado'], 'cerrada');
    expect(cruda.data()!.containsKey('chat'), isFalse);
  });

  test('tres parejas juegan a la vez sin mezclarse', () async {
    Future<Partida> jugar(Jugador p, Jugador q, String letra) async {
      await p.crear(2);
      await q.unirseA(p);
      await p.partida.modificarCategorias((_) => ['Cat $letra', 'Otra $letra']);
      for (var n = 1; n <= 2; n++) {
        await Future.wait(
            [p.partida.pulsarListo(p.uid), q.partida.pulsarListo(q.uid)]);
        await q.ronda.guardarRespuestas(n, q.uid, ['$letra q', '']);
        expect(await p.ronda.parar(n, p.uid, ['$letra p', '$letra r']),
            ResultadoStop.ganado);
        expect(await q.ronda.leerRespuestas(n, p.uid, 2),
            ['$letra p', '$letra r']);
        await Future.wait(
            [p.ronda.confirmar(n, p.uid), q.ronda.confirmar(n, q.uid)]);
      }
      return (await p.leerPartida())!;
    }

    final r = await Future.wait(
        [jugar(a, b, 'A'), jugar(c, d, 'C'), jugar(e, f, 'E')]);
    expect({for (final p in r) p.codigo}.length, 3);
    final parejas = [(a, b, 'A'), (c, d, 'C'), (e, f, 'E')];
    for (var i = 0; i < 3; i++) {
      final (p, q, letra) = parejas[i];
      expect(r[i].estado, EstadoPartida.terminada);
      expect(r[i].categorias, ['Cat $letra', 'Otra $letra']);
      expect(r[i].marcador, {p.uid: 40, q.uid: 20});
    }
  });

  test('códigos: inexistente, sala completa y una sola partida por persona',
      () async {
    Matcher error(String m) =>
        throwsA(isA<ErrorJuego>().having((e) => e.mensaje, 'mensaje', m));
    await expectLater(
        c.salas.unirse(c.uid, 'ZZZZ'), error(mensajeSalaNoExiste));
    await preparar(a, b);
    await expectLater(
        c.salas.unirse(c.uid, a.codigo), error(mensajeSalaCompleta));
    await expectLater(a.salas.crear(a.uid, 3), error(mensajeYaEnSala));
    await c.crear(3);
    await expectLater(b.salas.unirse(b.uid, c.codigo), error(mensajeYaEnSala));
    // Otra pareja no puede leer esta sala.
    await expectLater(
        c.db.doc('salas/${a.codigo}').get(const GetOptions(source: Source.server)),
        throwsA(isA<FirebaseException>()));
  });

  test('dos entran a la vez con el mismo código: solo uno', () async {
    await a.crear(3);
    final r = await Future.wait([
      for (final j in [b, c])
        j.salas
            .unirse(j.uid, a.codigo)
            .then((_) => true, onError: (_) => false),
    ]);
    expect(r.where((ok) => ok).length, 1);
    expect((await a.leerPartida())!.jugadores.length, 2);
  });

  test('los dos Listo a la vez: una sola letra', () async {
    for (var i = 0; i < 5; i++) {
      await limpiar();
      await preparar(a, b);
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
    await preparar(a, b);
    await a.partida.modificarCategorias((_) => []);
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

  test('tras cancelar se puede crear otra sin esperar al rival', () async {
    await empezar();
    final anterior = a.codigo;
    await b.partida.cancelar(b.uid);
    await b.crear(4);
    expect(b.codigo, isNot(anterior));
    expect((await b.leerPartida())!.estado, EstadoPartida.creada);
    expect((await a.leerPartida())!.estado, EstadoPartida.cancelada);
  });
}
