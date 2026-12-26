/// D-040 / D-054: la pantalla es una función pura del estado del servidor.
library;

import 'modelos.dart';

enum Pantalla {
  /// Inicio sin partida activa visible para mí.
  inicioSinPartida,

  /// Partida creada por mí, esperando al otro.
  inicioEsperando,

  categorias,
  ronda,
  revision,
  entreRondas,
  fin,
  avisoCancelacion,
}

/// La sala en la que estoy: la activa o, si no hay, la acabada más reciente
/// de la que aún no he salido.
Partida? miSala(Iterable<Partida> salas, String yo) {
  Partida? mejor;
  for (final s in salas) {
    if (!s.participa(yo) || s.haSalido(yo)) continue;
    if (mejor == null ||
        (s.activa && !mejor.activa) ||
        (s.activa == mejor.activa &&
            (s.creadaEn ?? DateTime(9999))
                .isAfter(mejor.creadaEn ?? DateTime(9999)))) {
      mejor = s;
    }
  }
  return mejor;
}

Pantalla pantallaPara(Partida? partida, String yo) {
  if (partida == null) return Pantalla.inicioSinPartida;

  switch (partida.estado) {
    case EstadoPartida.creada:
      return partida.creador == yo
          ? Pantalla.inicioEsperando
          : Pantalla.inicioSinPartida;
    case EstadoPartida.terminada:
      if (!partida.participa(yo) || partida.haSalido(yo)) {
        return Pantalla.inicioSinPartida;
      }
      return Pantalla.fin;
    case EstadoPartida.cancelada:
      if (!partida.participa(yo) ||
          partida.haSalido(yo) ||
          partida.canceladaPor == yo) {
        return Pantalla.inicioSinPartida;
      }
      return Pantalla.avisoCancelacion;
    case EstadoPartida.categorias:
      return partida.participa(yo)
          ? Pantalla.categorias
          : Pantalla.inicioSinPartida;
    case EstadoPartida.enCurso:
      if (!partida.participa(yo)) return Pantalla.inicioSinPartida;
      return switch (partida.estadoRonda) {
        EstadoRonda.jugando => Pantalla.ronda,
        EstadoRonda.revision => Pantalla.revision,
        EstadoRonda.cerrada || null => Pantalla.entreRondas,
      };
  }
}
