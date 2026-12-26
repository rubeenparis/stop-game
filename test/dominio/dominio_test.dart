import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:stop/dominio/constantes.dart';
import 'package:stop/dominio/enrutado.dart';
import 'package:stop/dominio/letras.dart';
import 'package:stop/dominio/marcas.dart';
import 'package:stop/dominio/modelos.dart';
import 'package:stop/dominio/normalizacion.dart';
import 'package:stop/dominio/puntuacion.dart';
import 'package:stop/dominio/validacion.dart';

void main() {
  group('T-011 normalizar', () {
    test('quita tildes y mayúsculas', () {
      expect(normalizar('Málaga'), normalizar('malaga'));
    });
    test('quita espacios, guiones, puntos y apóstrofos', () {
      expect(normalizar(' Coca-Cola '), 'cocacola');
      expect(normalizar("O'Donnell"), 'odonnell');
      expect(normalizar('O’Donnell'), 'odonnell');
      expect(normalizar('S.L.'), 'sl');
      expect(normalizar('Nueva York'), 'nuevayork');
    });
    test('conserva ñ y ü', () {
      expect(normalizar('España'), isNot(normalizar('Espana')));
      expect(normalizar('pingüino'), isNot(normalizar('pinguino')));
      expect(normalizar('ÑU'), 'ñu');
    });
    test('vacío', () => expect(normalizar(''), ''));
    test('sugerirIguales no sugiere vacías', () {
      expect(
        sugerirIguales(['Málaga', '', 'Perro', ' '], ['malaga', '', 'Gato', ' ']),
        [EstadoIgual.sugerido, EstadoIgual.no, EstadoIgual.no, EstadoIgual.no],
      );
    });
  });

  group('T-012 sortearLetra', () {
    test('nunca devuelve usadas ni fuera del conjunto', () {
      final r = Random(1);
      final usadas = ['A', 'B', 'C'];
      for (var i = 0; i < 200; i++) {
        final l = sortearLetra(usadas, r);
        expect(letras, contains(l));
        expect(usadas, isNot(contains(l)));
      }
    });
    test('con 21 usadas devuelve la restante', () {
      final usadas = letras.where((l) => l != 'Q');
      expect(sortearLetra(usadas, Random()), 'Q');
    });
    test('con 22 usadas lanza error', () {
      expect(() => sortearLetra(letras, Random()), throwsStateError);
    });
    test('determinista con semilla', () {
      expect(sortearLetra(const [], Random(42)),
          sortearLetra(const [], Random(42)));
    });
    test('22 letras sin Ñ K W X Y', () {
      expect(letras.length, 22);
      for (final l in ['Ñ', 'K', 'W', 'X', 'Y']) {
        expect(letras, isNot(contains(l)));
      }
    });
  });

  group('T-013 puntuar', () {
    Map<String, List<int>> p(
      List<String> a,
      List<String> b,
      List<EstadoIgual> igual, {
      List<bool>? invA,
      List<bool>? invB,
    }) =>
        puntuar(
          respuestas: {'a': a, 'b': b},
          igual: igual,
          invalidas: {
            'a': invA ?? List.filled(a.length, false),
            'b': invB ?? List.filled(b.length, false),
          },
        );

    test('distintas → 10/10', () {
      expect(p(['Perro'], ['Gato'], [EstadoIgual.no]), {'a': [10], 'b': [10]});
    });
    test('aceptado y sugerido → 5/5', () {
      expect(p(['x'], ['x'], [EstadoIgual.aceptado]), {'a': [5], 'b': [5]});
      expect(p(['x'], ['X'], [EstadoIgual.sugerido]), {'a': [5], 'b': [5]});
    });
    test('descartado → 10/10', () {
      expect(p(['x'], ['x'], [EstadoIgual.descartado]),
          {'a': [10], 'b': [10]});
    });
    test('vacía → 0 y el otro 10 sin bonificación', () {
      expect(p([''], ['Gato'], [EstadoIgual.no]), {'a': [0], 'b': [10]});
      expect(p(['  '], [''], [EstadoIgual.no]), {'a': [0], 'b': [0]});
    });
    test('no válida → 0', () {
      expect(p(['Perro'], ['Gato'], [EstadoIgual.no], invB: [true]),
          {'a': [10], 'b': [0]});
    });
    test('igual con una no válida (dato incoherente) no da 5', () {
      expect(p(['x'], ['x'], [EstadoIgual.aceptado], invA: [true]),
          {'a': [0], 'b': [10]});
    });
    test('suma', () {
      final r = p(['a', 'b', ''], ['a', 'c', 'd'],
          [EstadoIgual.aceptado, EstadoIgual.no, EstadoIgual.no]);
      expect(sumar(r['a']!), 15);
      expect(sumar(r['b']!), 25);
    });
  });

  group('T-014 marcas', () {
    test('= deshabilitado con vacía o no válida', () {
      expect(
          puedeMarcarIgual(
              respuestaA: 'x', respuestaB: '', invalidaA: false, invalidaB: false),
          isFalse);
      expect(
          puedeMarcarIgual(
              respuestaA: 'x', respuestaB: 'y', invalidaA: true, invalidaB: false),
          isFalse);
      expect(
          puedeMarcarIgual(
              respuestaA: 'x', respuestaB: 'y', invalidaA: false, invalidaB: false),
          isTrue);
    });
    test('✗ deshabilitado si igual efectivo o vacía', () {
      expect(puedeMarcarInvalida(respuesta: 'x', igual: EstadoIgual.sugerido),
          isFalse);
      expect(puedeMarcarInvalida(respuesta: 'x', igual: EstadoIgual.aceptado),
          isFalse);
      expect(puedeMarcarInvalida(respuesta: ' ', igual: EstadoIgual.no),
          isFalse);
      expect(puedeMarcarInvalida(respuesta: 'x', igual: EstadoIgual.descartado),
          isTrue);
    });
    test('alternarIgual', () {
      expect(alternarIgual(EstadoIgual.sugerido), EstadoIgual.aceptado);
      expect(alternarIgual(EstadoIgual.aceptado), EstadoIgual.descartado);
      expect(alternarIgual(EstadoIgual.no), EstadoIgual.aceptado);
      expect(alternarIgual(EstadoIgual.descartado), EstadoIgual.aceptado);
    });
  });

  group('salas', () {
    test('código: 4 letras válidas; se normaliza al escribirlo', () {
      final r = Random(1);
      for (var i = 0; i < 200; i++) {
        final c = generarCodigo(r);
        expect(normalizarCodigo(c), c);
      }
      expect(normalizarCodigo(' bc df '), 'BCDF');
      for (final malo in ['', 'BCD', 'BCDFG', 'ABCD', 'BC1F', 'ÑCDF']) {
        expect(normalizarCodigo(malo), isNull, reason: malo);
      }
    });
    test('miSala: la activa, o la acabada de la que no he salido', () {
      Partida s(String c, EstadoPartida e,
              {List<String> j = const ['yo', 'otro'],
              Map<String, bool> salidos = const {},
              int dia = 1}) =>
          Partida(
              codigo: c,
              estado: e,
              creador: j.first,
              jugadores: j,
              numRondas: 3,
              salidos: salidos,
              creadaEn: DateTime(2027, 1, dia));
      final vieja = s('A', EstadoPartida.terminada, dia: 5);
      final activa = s('B', EstadoPartida.enCurso);
      expect(miSala([vieja, activa], 'yo')?.codigo, 'B');
      expect(miSala([activa, vieja], 'yo')?.codigo, 'B');
      expect(miSala([s('D', EstadoPartida.cancelada), vieja], 'yo')?.codigo, 'A');
      expect(
          miSala([s('C', EstadoPartida.terminada, salidos: {'yo': true})], 'yo'),
          isNull);
      expect(miSala([s('E', EstadoPartida.enCurso, j: ['p', 'q'])], 'yo'), isNull);
    });
  });

  group('T-015 pantallaPara', () {
    Partida partida(
      EstadoPartida estado, {
      EstadoRonda? ronda,
      Map<String, bool> salidos = const {},
      String? canceladaPor,
      List<String> jugadores = const ['yo', 'otro'],
      String creador = 'yo',
    }) =>
        Partida(
          estado: estado,
          creador: creador,
          jugadores: jugadores,
          numRondas: 10,
          estadoRonda: ronda,
          salidos: salidos,
          canceladaPor: canceladaPor,
        );

    test('sin partida', () {
      expect(pantallaPara(null, 'yo'), Pantalla.inicioSinPartida);
    });
    test('creada', () {
      final p = partida(EstadoPartida.creada, jugadores: ['yo']);
      expect(pantallaPara(p, 'yo'), Pantalla.inicioEsperando);
      expect(pantallaPara(p, 'otro'), Pantalla.inicioSinPartida);
    });
    test('categorias', () {
      expect(pantallaPara(partida(EstadoPartida.categorias), 'yo'),
          Pantalla.categorias);
    });
    test('en curso según ronda', () {
      expect(
          pantallaPara(
              partida(EstadoPartida.enCurso, ronda: EstadoRonda.jugando), 'yo'),
          Pantalla.ronda);
      expect(
          pantallaPara(
              partida(EstadoPartida.enCurso, ronda: EstadoRonda.revision), 'yo'),
          Pantalla.revision);
      expect(
          pantallaPara(
              partida(EstadoPartida.enCurso, ronda: EstadoRonda.cerrada), 'yo'),
          Pantalla.entreRondas);
    });
    test('terminada con y sin salir', () {
      expect(pantallaPara(partida(EstadoPartida.terminada), 'yo'),
          Pantalla.fin);
      expect(
          pantallaPara(
              partida(EstadoPartida.terminada, salidos: {'yo': true}), 'yo'),
          Pantalla.inicioSinPartida);
    });
    test('cancelada', () {
      final p = partida(EstadoPartida.cancelada, canceladaPor: 'otro');
      expect(pantallaPara(p, 'yo'), Pantalla.avisoCancelacion);
      expect(pantallaPara(p, 'otro'), Pantalla.inicioSinPartida);
      final vista = partida(EstadoPartida.cancelada,
          canceladaPor: 'otro', salidos: {'yo': true});
      expect(pantallaPara(vista, 'yo'), Pantalla.inicioSinPartida);
    });
  });

  group('validación', () {
    test('categoría', () {
      expect(validarCategoria('  '), isNotNull);
      expect(validarCategoria('a' * 25), isNotNull);
      expect(validarCategoria('País'), isNull);
    });
    test('apodo', () {
      expect(validarApodo(''), isNotNull);
      expect(validarApodo('a' * 21), isNotNull);
      expect(validarApodo('Rubén'), isNull);
    });
    test('apodo inicial', () {
      expect(apodoInicial('Rubén París'), 'Rubén');
      expect(apodoInicial(null), 'Jugador');
    });
    test('todasRellenas', () {
      expect(todasRellenas(['a', ' ']), isFalse);
      expect(todasRellenas(['a', 'b']), isTrue);
    });
    test('límites', () {
      expect(numRondasValido(0), isFalse);
      expect(numRondasValido(23), isFalse);
      expect(numCategoriasValido(13), isFalse);
      expect(maxLongRespuesta, 40);
    });
  });
}
