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
  final completarStop = Completer<ResultadoStop>();

  @override
  Future<List<String>> leerRespuestas(int n, String uid, int c) async =>
      List.filled(c, '');

  @override
  Future<void> guardarRespuestas(int n, String uid, List<String> v) async =>
      guardados.add(v);

  @override
  Future<ResultadoStop> parar(int n, String uid, List<String> v) {
    paradas.add(v);
    return completarStop.future;
  }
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
);

const _ronda = Ronda(
  numero: 1,
  letra: 'M',
  estado: EstadoRonda.jugando,
  igual: [EstadoIgual.no, EstadoIgual.no],
  invalidas: {},
);

Future<_RepoRondaFalso> _montar(WidgetTester tester, {bool conexion = true}) async {
  final repo = _RepoRondaFalso();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      uidProvider.overrideWithValue('yo'),
      repoRondaProvider.overrideWithValue(repo),
      rondaProvider(1).overrideWith((ref) => Stream.value(_ronda)),
      apodosProvider.overrideWith((ref) => Stream.value({'yo': 'Yo', 'otro': 'Otro'})),
      conexionProvider.overrideWith(() => _Conexion(conexion)),
    ],
    child: const MaterialApp(home: PantallaRonda(partida: _partida)),
  ));
  await tester.pumpAndSettle();
  return repo;
}

FilledButton _stop(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const Key('boton-stop')));

void main() {
  testWidgets('T-044 muestra letra, ronda y sin temporizador', (tester) async {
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

  testWidgets('D-032 lo escrito se guarda tras el debounce', (tester) async {
    final repo = await _montar(tester);
    await tester.enterText(find.byType(TextField).at(0), 'Malta');
    await tester.pump(const Duration(milliseconds: 600));
    expect(repo.guardados.last, ['Malta', '']);
  });
}
