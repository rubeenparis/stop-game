/// D-051: sorteo de letras (REQ-030 … REQ-032).
library;

import 'dart:math';

import 'constantes.dart';

/// Letras aún disponibles en la partida, en el orden de [letras].
List<String> letrasDisponibles(Iterable<String> usadas) {
  final usadasSet = usadas.toSet();
  return [for (final l in letras) if (!usadasSet.contains(l)) l];
}

/// Elige una letra al azar que no esté en [usadas].
///
/// Lanza [StateError] si no quedan letras (no debería ocurrir: REQ-034).
String sortearLetra(Iterable<String> usadas, Random random) {
  final disponibles = letrasDisponibles(usadas);
  if (disponibles.isEmpty) {
    throw StateError('No quedan letras disponibles');
  }
  return disponibles[random.nextInt(disponibles.length)];
}
