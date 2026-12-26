import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stop/datos/repositorio_ronda.dart';
import 'package:stop/dominio/modelos.dart';
import 'package:stop/estado/providers.dart';
import 'package:stop/ui/pantallas/ronda.dart';

class _RepoRondaFalso extends Fake implements RepositorioRonda {
  final guardados = <List<String>>[];
  final paradas = <List<String>>[];
  final tiempos = <bool>[];
  final completarStop = Completer<ResultadoStop>();

  @override
  Future<List<String>> leerRespuestas(int n, String uid, int c) async =>
      List.filled(c, '');

  @override
  Future<void> guardarRespuestas(int n, String uid, List<String> v) async =>
      guardados.add(v);

  @override
  Future<ResultadoStop> parar(int n, String uid, List<String> v,
      {bool tiempoCumplido = false}) {
    paradas.add(v);
    tiempos.add(tiempoCumplido);
    return completarStop.future;
  }
}

/// Emite primero la ronda 1 de otra partida, como hace la caché.
class _RepoConCache extends Fake implements RepositorioRonda {
  @override
  Stream<Ronda?> ronda(int n) => Stream.fromIterable(const [
        Ronda(
          numero: 1,
          letra: 'Z',
          estado: EstadoRonda.cerrada,
          igual: [],
          invalidas: {},
        ),
        _ronda,
      ]);
}

class _Conexion extends ConexionNotifier {
  _Conexion(this.valor);
  final bool valor;
  @override
  bool build() => valor;
}

const _partida = Partida(
  estado: EstadoPartida.enCurso,
  creador: 'yo',
  jugadores: ['yo', 'otro'],
  numRondas: 3,
  categorias: ['País', 'Fruta'],
  rondaActual: 1,
  estadoRonda: EstadoRonda.jugando,
  letrasUsadas: ['M'],
);

const _ronda = Ronda(
  numero: 1,
  letra: 'M',
  estado: EstadoRonda.jugando,
  igual: [EstadoIgual.no, EstadoIgual.no],
  invalidas: {},
);

Future<_RepoRondaFalso> _montar(WidgetTester tester,
    {bool conexion = true, bool cuentaAtras = false, Ronda ronda = _ronda}) async {
  final repo = _RepoRondaFalso();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      uidProvider.overrideWithValue('yo'),
      repoRondaProvider.overrideWithValue(repo),
      rondaProvider(1).overrideWith((ref) => Stream.value(ronda)),
      apodosProvider.overrideWith((ref) => Stream.value({'yo': 'Yo', 'otro': 'Otro'})),
      conexionProvider.overrideWith(() => _Conexion(conexion)),
    ],
    child: MaterialApp(
        home: PantallaRonda(partida: _partida, conCuentaAtras: cuentaAtras)),
  ));
  await tester.pump();
  await tester.pump();
  return repo;
}

FilledButton _stop(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const Key('boton-stop')));

void main() {
  testWidgets('T-044 muestra letra y ronda', (tester) async {
    await _montar(tester);
    expect(find.text('M'), findsOneWidget);
    expect(find.text('Ronda 1/3'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('T-044 STOP deshabilitado con un campo vacío o con espacios',
      (tester) async {
    await _montar(tester);
    expect(_stop(tester).onPressed, isNull);
    await tester.enterText(find.byType(TextField).at(0), 'Malta');
    await tester.enterText(find.byType(TextField).at(1), '   ');
    await tester.pump();
    expect(_stop(tester).onPressed, isNull);
    await tester.enterText(find.byType(TextField).at(1), 'Mango');
    await tester.pump();
    expect(_stop(tester).onPressed, isNotNull);
  });

  testWidgets('T-044 al pulsar STOP se bloquea en el mismo frame (RNF-001)',
      (tester) async {
    final repo = await _montar(tester);
    await tester.enterText(find.byType(TextField).at(0), 'Malta');
    await tester.enterText(find.byType(TextField).at(1), 'Mango');
    await tester.pump();
    await tester.tap(find.byKey(const Key('boton-stop')));
    await tester.pump();
    expect(find.text('STOP enviado'), findsOneWidget);
    for (final campo in tester.widgetList<TextField>(find.byType(TextField))) {
      expect(campo.enabled, isFalse);
    }
    expect(repo.paradas.single, ['Malta', 'Mango']);
    repo.completarStop.complete(ResultadoStop.ganado);
    await tester.pumpAndSettle();
  });

  testWidgets('T-044 sin conexión: STOP deshabilitado con motivo (REQ-059)',
      (tester) async {
    await _montar(tester, conexion: false);
    await tester.enterText(find.byType(TextField).at(0), 'Malta');
    await tester.enterText(find.byType(TextField).at(1), 'Mango');
    await tester.pump();
    expect(_stop(tester).onPressed, isNull);
    expect(find.text('STOP (sin conexión)'), findsOneWidget);
  });

  testWidgets('cuenta atrás 3, 2, 1: sin letra ni escritura hasta el final',
      (tester) async {
    await _montar(tester, cuentaAtras: true);
    for (final n in ['3', '2', '1']) {
      expect(find.text(n), findsOneWidget);
      expect(find.text('M'), findsNothing);
      expect(
          tester.widget<TextField>(find.byType(TextField).first).enabled, isFalse);
      expect(_stop(tester).onPressed, isNull);
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('M'), findsOneWidget);
    expect(
        tester.widget<TextField>(find.byType(TextField).first).enabled, isTrue);
  });

  testWidgets('STOP con casillas vacías: solo a los 10 s de juego',
      (tester) async {
    final repo = await _montar(tester, cuentaAtras: true);
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('STOP en 10 s'), findsOneWidget);
    for (var i = 0; i < 9; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('STOP en 1 s'), findsOneWidget);
    expect(_stop(tester).onPressed, isNull);
    await tester.pump(const Duration(seconds: 1));
    expect(_stop(tester).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('boton-stop')));
    await tester.pump();
    expect(repo.paradas.single, ['', '']);
    expect(repo.tiempos.single, isTrue);
    repo.completarStop.complete(ResultadoStop.ganado);
    await tester.pumpAndSettle();
  });

  testWidgets('la letra es la de esta partida, no la de una ronda en caché',
      (tester) async {
    await _montar(tester,
        ronda: const Ronda(
          numero: 1,
          letra: 'Z',
          estado: EstadoRonda.cerrada,
          igual: [EstadoIgual.no, EstadoIgual.no],
          invalidas: {},
        ));
    expect(find.text('M'), findsOneWidget);
    expect(find.text('Z'), findsNothing);
  });

  test('rondaProvider descarta la ronda de una partida anterior', () async {
    final c = ProviderContainer(overrides: [
      partidaProvider.overrideWithValue(const AsyncValue.data(_partida)),
      repoRondaProvider.overrideWithValue(_RepoConCache()),
    ]);
    addTearDown(c.dispose);
    final vistas = <String?>[];
    c.listen(rondaProvider(1), (_, r) => vistas.add(r.value?.letra),
        fireImmediately: true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(vistas, isNot(contains('Z')));
    expect(vistas.last, 'M');
  });

  testWidgets('D-032 lo escrito se guarda tras el debounce', (tester) async {
    final repo = await _montar(tester);
    await tester.enterText(find.byType(TextField).at(0), 'Malta');
    await tester.pump(const Duration(milliseconds: 600));
    expect(repo.guardados.last, ['Malta', '']);
  });
}
