import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stop/datos/mapeo.dart';
import 'package:stop/dominio/modelos.dart';

void main() {
  test('T-010 partida ida y vuelta', () {
    const p = Partida(
      estado: EstadoPartida.enCurso,
      creador: 'a',
      jugadores: ['a', 'b'],
      numRondas: 5,
      categorias: ['País', 'Fruta'],
      listos: {'a': true},
      rondaActual: 2,
      estadoRonda: EstadoRonda.revision,
      letrasUsadas: ['M', 'P'],
      marcador: {'a': 20, 'b': 15},
      salidos: {},
    );
    final mapa = partidaAMapa(p);
    mapa['creadaEn'] = Timestamp.fromDate(DateTime.utc(2026, 1, 1));
    final vuelta = partidaDesdeMapa(mapa);
    expect(partidaAMapa(vuelta), partidaAMapa(p));
    expect(vuelta.creadaEn, DateTime.utc(2026, 1, 1).toLocal());
  });

  test('T-010 ronda ida y vuelta', () {
    const r = Ronda(
      numero: 1,
      letra: 'M',
      estado: EstadoRonda.cerrada,
      igual: [EstadoIgual.aceptado, EstadoIgual.no],
      invalidas: {
        'a': [false, true],
        'b': [false, false],
      },
      paradaPor: 'a',
      confirmados: {'a': true, 'b': true},
      puntos: {
        'a': [5, 0],
        'b': [5, 10],
      },
    );
    expect(rondaAMapa(rondaDesdeMapa(rondaAMapa(r))), rondaAMapa(r));
  });

  test('respuestas rellena hasta el número de categorías', () {
    expect(respuestasDesdeMapa(null, 2), ['', '']);
    expect(
        respuestasDesdeMapa({
          'valores': ['x']
        }, 3),
        ['x', '', '']);
  });
}
