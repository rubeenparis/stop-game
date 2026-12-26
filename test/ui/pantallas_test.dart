import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:stop/app.dart';
import 'package:stop/datos/errores.dart';
import 'package:stop/datos/repositorio_auth.dart';
import 'package:stop/datos/repositorio_jugadores.dart';
import 'package:stop/datos/repositorio_partida.dart';
import 'package:stop/datos/repositorio_ronda.dart';
import 'package:stop/datos/repositorio_salas.dart';
import 'package:stop/dominio/modelos.dart';
import 'package:stop/estado/providers.dart';
import 'package:stop/ui/pantallas/acceso.dart';

class _Auth extends Fake implements RepositorioAuth {
  Object? error;
  @override
  Future<void> entrar() async {
    if (error != null) throw error!;
  }
}

class _Jugadores extends Fake implements RepositorioJugadores {
  final apodos_ = <String>[];
  @override
  Future<void> guardarApodo(String uid, String apodo) async =>
      apodos_.add(apodo);
}

class _SalasRepo extends Fake implements RepositorioSalas {
  final llamadas = <String>[];
  Object? error;
  @override
  Future<String> crear(String uid, int n) async {
    llamadas.add('crear $n');
    return 'BCDF';
  }

  @override
  Future<void> unirse(String uid, String codigo) async {
    llamadas.add('unirse $codigo');
    if (error != null) throw error!;
  }
}

class _PartidaRepo extends Fake implements RepositorioPartida {
  final llamadas = <String>[];
  List<String> lista = [];
  @override
  Future<void> cancelar(String uid) async => llamadas.add('cancelar');
  @override
  Future<void> salir(String uid) async => llamadas.add('salir');
  @override
  Future<void> pulsarListo(String uid) async => llamadas.add('listo');
  @override
  Future<void> modificarCategorias(
          List<String> Function(List<String>) cambio) async =>
      lista = cambio(List.of(lista));
}

class _RondaRepo extends Fake implements RepositorioRonda {
  final llamadas = <String>[];
  @override
  Future<List<String>> leerRespuestas(int n, String uid, int c) async =>
      List.filled(c, '');
  @override
  Future<void> alternarIgual(int n, int i) async => llamadas.add('igual $i');
  @override
  Future<void> alternarInvalida(int n, String uid, int i) async =>
      llamadas.add('invalida $uid $i');
  @override
  Future<void> confirmar(int n, String uid) async => llamadas.add('confirmar');
  Object? errorChat;
  @override
  Future<void> enviarMensaje(int n, String uid, String texto) async {
    llamadas.add('chat $texto');
    if (errorChat != null) throw errorChat!;
  }
}

class _Conexion extends ConexionNotifier {
  _Conexion(this.valor);
  final bool valor;
  @override
  bool build() => valor;
}

final _partidaFalsa =
    NotifierProvider<_PartidaFalsa, Partida?>(_PartidaFalsa.new);

class _PartidaFalsa extends Notifier<Partida?> {
  @override
  Partida? build() => null;
  void poner(Partida p) => state = p;
}

class _Entorno {
  final salas = _SalasRepo();
  final partidas = _PartidaRepo();
  final rondas = _RondaRepo();
  final jugadores = _Jugadores();
  final ronda = StreamController<Ronda?>.broadcast();
}

Partida _p(
  EstadoPartida estado, {
  EstadoRonda? ronda,
  List<String> jugadores = const ['yo', 'otro'],
  String creador = 'yo',
  List<String> categorias = const ['País', 'Fruta'],
  Map<String, bool> listos = const {},
  Map<String, int> marcador = const {},
  String? canceladaPor,
}) =>
    Partida(
      codigo: 'BCDF',
      estado: estado,
      creador: creador,
      jugadores: jugadores,
      numRondas: 3,
      categorias: categorias,
      listos: listos,
      rondaActual: ronda == null ? 0 : 1,
      estadoRonda: ronda,
      marcador: marcador,
      canceladaPor: canceladaPor,
    );

Ronda _r({
  EstadoRonda estado = EstadoRonda.revision,
  List<EstadoIgual> igual = const [EstadoIgual.sugerido, EstadoIgual.no],
  Map<String, bool> confirmados = const {},
  Map<String, List<int>>? puntos,
  List<MensajeChat> chat = const [],
}) =>
    Ronda(
      numero: 1,
      letra: 'M',
      estado: estado,
      igual: igual,
      invalidas: const {
        'yo': [false, false],
        'otro': [false, false],
      },
      paradaPor: 'otro',
      confirmados: confirmados,
      puntos: puntos,
      chat: chat,
    );

Future<_Entorno> _montar(
  WidgetTester tester,
  Partida? partida, {
  Ronda? ronda,
  bool conexion = true,
  List<Override> extra = const [],
}) async {
  final e = _Entorno();
  addTearDown(e.ronda.close);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      uidProvider.overrideWithValue('yo'),
      partidaProvider.overrideWithValue(AsyncValue.data(partida)),
      apodosProvider
          .overrideWith((ref) => Stream.value({'yo': 'Ana', 'otro': 'Beto'})),
      repoSalasProvider.overrideWithValue(e.salas),
      repoPartidaProvider.overrideWithValue(e.partidas),
      repoRondaProvider.overrideWithValue(e.rondas),
      repoJugadoresProvider.overrideWithValue(e.jugadores),
      conexionProvider.overrideWith(() => _Conexion(conexion)),
      rondaProvider(1).overrideWith((ref) async* {
        yield ronda;
        yield* e.ronda.stream;
      }),
      respuestasProvider((1, 'yo', 2))
          .overrideWith((ref) => Stream.value(['Málaga', 'Mango'])),
      respuestasProvider((1, 'otro', 2))
          .overrideWith((ref) => Stream.value(['malaga', ''])),
      ...extra,
    ],
    child: const MaterialApp(home: PantallaJuego()),
  ));
  await tester.pumpAndSettle();
  return e;
}

ButtonStyleButton _boton(WidgetTester t, String texto) =>
    t.widget<ButtonStyleButton>(find.ancestor(
        of: find.text(texto),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));

void main() {
  group('T-041 acceso', () {
    Future<void> abrir(WidgetTester t, Object error) async {
      await t.pumpWidget(ProviderScope(
        overrides: [repoAuthProvider.overrideWithValue(_Auth()..error = error)],
        child: const MaterialApp(home: PantallaAcceso()),
      ));
      await t.tap(find.text('Entrar con Google'));
      await t.pumpAndSettle();
    }

    testWidgets('cuenta no autorizada', (t) async {
      await abrir(t, const ErrorJuego(mensajeNoAutorizada));
      expect(find.text('Esta cuenta no está autorizada'), findsOneWidget);
    });
    testWidgets('un error técnico no se muestra tal cual', (t) async {
      await abrir(t, Exception('ApiException: 10'));
      expect(find.textContaining('ApiException'), findsNothing);
      expect(find.text(mensajeGenerico), findsOneWidget);
    });
  });

  group('T-042 inicio', () {
    testWidgets('crear sala propone 10 rondas', (t) async {
      final e = await _montar(t, null);
      await t.tap(find.text('Crear sala'));
      await t.pumpAndSettle();
      expect(find.text('10 rondas'), findsOneWidget);
      await t.tap(find.text('Crear'));
      await t.pumpAndSettle();
      expect(e.salas.llamadas, ['crear 10']);
    });
    testWidgets('volver no crea nada', (t) async {
      final e = await _montar(t, null);
      await t.tap(find.text('Crear sala'));
      await t.pumpAndSettle();
      await t.tap(find.text('Volver'));
      await t.pumpAndSettle();
      expect(e.salas.llamadas, isEmpty);
    });
    testWidgets('esperando rival: muestra el código y lo copia', (t) async {
      String? copiado;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform, (m) async {
        if (m.method == 'Clipboard.setData') {
          copiado = (m.arguments as Map)['text'] as String;
        }
        return null;
      });
      await _montar(t, _p(EstadoPartida.creada, jugadores: ['yo']));
      expect(find.text('BCDF'), findsOneWidget);
      await t.tap(find.text('Copiar código'));
      await t.pumpAndSettle();
      expect(copiado, 'BCDF');
      expect(find.text('Cancelar sala'), findsOneWidget);
    });
    testWidgets('unirse con código: valida, normaliza y muestra errores',
        (t) async {
      final e = await _montar(t, null);
      e.salas.error = const ErrorJuego(mensajeSalaNoExiste);
      await t.tap(find.text('Unirse con código'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'AB');
      await t.tap(find.text('Unirse'));
      await t.pumpAndSettle();
      expect(find.textContaining('4 letras'), findsOneWidget);
      expect(e.salas.llamadas, isEmpty);
      await t.enterText(find.byType(TextField), 'bcdf ');
      await t.tap(find.text('Unirse'));
      await t.pumpAndSettle();
      expect(e.salas.llamadas, ['unirse BCDF']);
      expect(find.text(mensajeSalaNoExiste), findsOneWidget);
    });
    testWidgets('cambiar apodo valida', (t) async {
      final e = await _montar(t, null);
      await t.tap(find.byType(PopupMenuButton<String>));
      await t.pumpAndSettle();
      expect(find.text('Cerrar sesión'), findsOneWidget);
      await t.tap(find.text('Cambiar apodo'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), '  ');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(find.text('El apodo no puede estar vacío.'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Lola');
      await t.tap(find.text('Guardar'));
      await t.pumpAndSettle();
      expect(e.jugadores.apodos_, ['Lola']);
    });
    testWidgets('sin conexión: banda y crear deshabilitado', (t) async {
      await _montar(t, null, conexion: false);
      expect(find.text('Sin conexión'), findsOneWidget);
      expect(_boton(t, 'Crear sala').onPressed, isNull);
    });
    testWidgets('aviso de cancelación', (t) async {
      final e = await _montar(
          t, _p(EstadoPartida.cancelada, canceladaPor: 'otro'));
      expect(find.text('Beto ha cancelado la partida'), findsOneWidget);
      await t.tap(find.text('Aceptar'));
      await t.pumpAndSettle();
      expect(e.partidas.llamadas, ['salir']);
    });
  });

  group('T-043 categorías', () {
    testWidgets('Listo deshabilitado sin categorías', (t) async {
      await _montar(t, _p(EstadoPartida.categorias, categorias: []));
      expect(_boton(t, 'Listo').onPressed, isNull);
    });
    testWidgets('añadir valida y recorta', (t) async {
      final e = await _montar(t, _p(EstadoPartida.categorias));
      await t.tap(find.byTooltip('Añadir'));
      await t.pumpAndSettle();
      expect(find.text('La categoría no puede estar vacía.'), findsOneWidget);
      await t.enterText(find.byType(TextField), ' Animal ');
      await t.tap(find.byTooltip('Añadir'));
      await t.pumpAndSettle();
      expect(e.partidas.lista, ['Animal']);
    });
    testWidgets('borrar acierta aunque el otro haya movido la lista',
        (t) async {
      final e = await _montar(t, _p(EstadoPartida.categorias));
      e.partidas.lista = ['Fruta', 'País', 'Color'];
      await t.tap(find.byTooltip('Eliminar').first); // País
      await t.pumpAndSettle();
      expect(e.partidas.lista, ['Fruta', 'Color']);
    });
    testWidgets('muestra el Listo del rival', (t) async {
      final e = await _montar(
          t, _p(EstadoPartida.categorias, listos: {'otro': true}));
      expect(find.text('Beto está listo'), findsOneWidget);
      await t.tap(find.text('Listo'));
      await t.pumpAndSettle();
      expect(e.partidas.llamadas, ['listo']);
    });
  });

  group('T-045 revisión', () {
    final enRevision = _p(EstadoPartida.enCurso, ronda: EstadoRonda.revision);

    testWidgets('respuestas, STOP y puntos provisionales', (t) async {
      await _montar(t, enRevision, ronda: _r());
      expect(find.text('STOP de Beto'), findsOneWidget);
      expect(find.text('Málaga'), findsOneWidget);
      expect(find.text('malaga'), findsOneWidget);
      expect(find.text('Ana  (+15)'), findsOneWidget);
      expect(find.text('Beto  (+5)'), findsOneWidget);
    });
    testWidgets('"igual" bloquea ✗; vacía bloquea "="', (t) async {
      final e = await _montar(t, enRevision, ronda: _r());
      final equis = find.byTooltip('Marcar "no válida"');
      expect(equis, findsNWidgets(3)); // la vacía no tiene ✗
      await t.tap(equis.at(0), warnIfMissed: false);
      await t.tap(find.byTooltip('Marcar como igual'), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(e.rondas.llamadas, isEmpty);
      await t.tap(equis.at(2)); // Mango
      await t.pumpAndSettle();
      expect(e.rondas.llamadas, ['invalida yo 1']);
    });
    testWidgets('avisa cuando se anula mi confirmación', (t) async {
      final e =
          await _montar(t, enRevision, ronda: _r(confirmados: {'yo': true}));
      expect(find.text('Has confirmado'), findsOneWidget);
      e.ronda.add(_r(igual: [EstadoIgual.descartado, EstadoIgual.no]));
      await t.pumpAndSettle();
      expect(find.textContaining('volver a confirmar'), findsOneWidget);
      await t.tap(find.text('Confirmar'));
      await t.pumpAndSettle();
      expect(e.rondas.llamadas, ['confirmar']);
    });

    const deBeto = MensajeChat(de: 'otro', texto: 'Mango no vale');
    testWidgets('chat cerrado: avisa de lo nuevo; abierto: enviar', (t) async {
      final e = await _montar(t, enRevision, ronda: _r());
      expect(find.byType(TextField), findsNothing);
      e.ronda.add(_r(chat: const [deBeto]));
      await t.pumpAndSettle();
      expect(find.text('Beto: Mango no vale'), findsOneWidget);
      expect(find.widgetWithText(Badge, '1'), findsOneWidget);

      await t.tap(find.text('Beto: Mango no vale'));
      await t.pumpAndSettle();
      expect(find.text('Mango no vale'), findsOneWidget);
      expect(find.widgetWithText(Badge, '1'), findsNothing);
      await t.tap(find.byTooltip('Enviar')); // vacío: no hace nada
      await t.enterText(find.byType(TextField), ' Claro que sí ');
      await t.tap(find.byTooltip('Enviar'));
      await t.pumpAndSettle();
      expect(e.rondas.llamadas, ['chat Claro que sí']);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '');

      // Al plegarlo, lo ya leído no cuenta como nuevo.
      await t.tap(find.text('Chat'));
      await t.pumpAndSettle();
      expect(find.widgetWithText(Badge, '1'), findsNothing);
    });
    testWidgets('chat: si falla el envío se recupera el texto', (t) async {
      final e = await _montar(t, enRevision, ronda: _r());
      e.rondas.errorChat = const ErrorJuego(mensajeGenerico);
      await t.tap(find.text('Chat'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'hola');
      await t.testTextInput.receiveAction(TextInputAction.send);
      await t.pumpAndSettle();
      expect(e.rondas.llamadas, ['chat hola']);
      expect(find.text(mensajeGenerico), findsOneWidget);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text,
          'hola');
    });
    testWidgets('chat con teclado en un móvil pequeño: cabe y no se pierde',
        (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 640);
      addTearDown(t.view.reset);
      await _montar(t, enRevision, ronda: _r(chat: const [deBeto]));
      await t.tap(find.text('Beto: Mango no vale'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'a medias');
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      await t.pumpAndSettle();
      expect(find.text('Confirmar'), findsNothing);
      expect(find.text('Mango no vale'), findsOneWidget);
      expect(find.text('Málaga'), findsOneWidget);
      expect(find.text('a medias'), findsOneWidget);
      t.view.viewInsets = FakeViewPadding.zero;
      await t.pumpAndSettle();
      expect(find.text('Confirmar'), findsOneWidget);
      expect(find.text('a medias'), findsOneWidget);
    });
  });

  group('cuenta atrás al cambiar de pantalla', () {
    Future<void> ir(WidgetTester t, List<Partida> pasos) async {
      final e = _Entorno();
      addTearDown(e.ronda.close);
      final c = ProviderContainer(overrides: [
        uidProvider.overrideWithValue('yo'),
        _partidaFalsa.overrideWith(_PartidaFalsa.new),
        partidaProvider
            .overrideWith((ref) => AsyncValue.data(ref.watch(_partidaFalsa))),
        apodosProvider.overrideWith((ref) => Stream.value({})),
        repoRondaProvider.overrideWithValue(e.rondas),
        conexionProvider.overrideWith(() => _Conexion(true)),
        rondaProvider(1).overrideWith((ref) => Stream.value(null)),
      ]);
      addTearDown(c.dispose);
      c.read(_partidaFalsa.notifier).poner(pasos.first);
      await t.pumpWidget(UncontrolledProviderScope(
          container: c, child: const MaterialApp(home: PantallaJuego())));
      await t.pump();
      for (final p in pasos.skip(1)) {
        c.read(_partidaFalsa.notifier).poner(p);
        await t.pump();
        await t.pump();
      }
    }

    final jugando = _p(EstadoPartida.enCurso, ronda: EstadoRonda.jugando);
    String letra(WidgetTester t) =>
        t.widget<Text>(find.byKey(const Key('letra'))).data!;

    testWidgets('al empezar la ronda sale el 3', (t) async {
      await ir(t, [_p(EstadoPartida.categorias), jugando]);
      expect(letra(t), '3');
      await t.pumpWidget(const SizedBox());
    });
    testWidgets('al reabrir la app a mitad de ronda no se repite', (t) async {
      await ir(t, [jugando]);
      expect(letra(t), isNot('3'));
      await t.pumpWidget(const SizedBox());
    });
  });

  group('T-046 entre rondas y final', () {
    testWidgets('puntos de la ronda y marcador', (t) async {
      await _montar(
          t,
          _p(EstadoPartida.enCurso,
              ronda: EstadoRonda.cerrada, marcador: {'yo': 15, 'otro': 5}),
          ronda: _r(estado: EstadoRonda.cerrada, puntos: {
            'yo': [5, 10],
            'otro': [5, 0],
          }));
      expect(find.text('Ana: +15'), findsOneWidget);
      expect(find.text('Beto: +5'), findsOneWidget);
      expect(find.text('Siguiente: ronda 2 de 3'), findsOneWidget);
    });
    testWidgets('ganador y empate', (t) async {
      await _montar(
          t, _p(EstadoPartida.terminada, marcador: {'yo': 5, 'otro': 20}));
      expect(find.text('Gana Beto'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await _montar(
          t, _p(EstadoPartida.terminada, marcador: {'yo': 5, 'otro': 5}));
      expect(find.text('Empate'), findsOneWidget);
    });
  });
}
