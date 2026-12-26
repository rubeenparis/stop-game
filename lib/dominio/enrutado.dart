/// D-040 / D-054: la pantalla es una función pura del estado del servidor.
library;

import 'modelos.dart';

enum Pantalla {
  /// Inicio sin partida activa visible para mí.
  inicioSinPartida,

  /// Partida creada por mí, esperando al otro.
  inicioEsperando,

  /// Partida creada por el otro: puedo unirme.
  inicioUnirse,
  categorias,
  ronda,
  revision,
  entreRondas,
  fin,
  avisoCancelacion,
}

Pantalla pantallaPara(Partida? partida, String yo) {
  if (partida == null) return Pantalla.inicioSinPartida;

  switch (partida.estado) {
    case EstadoPartida.creada:
      return partida.creador == yo
          ? Pantalla.inicioEsperando
          : Pantalla.inicioUnirse;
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
