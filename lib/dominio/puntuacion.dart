/// D-052: puntuación de una ronda (REQ-080, REQ-081, REQ-085).
library;

import 'modelos.dart';

const int puntosUnica = 10;
const int puntosIgual = 5;

/// Devuelve los puntos por categoría de cada jugador.
///
/// - Vacía o "no válida" → 0.
/// - "Igual" efectivo (sugerido o aceptado) con las dos respuestas válidas → 5.
/// - En otro caso → 10. Sin bonificación por respuesta única (REQ-081).
Map<String, List<int>> puntuar({
  required Map<String, List<String>> respuestas,
  required List<EstadoIgual> igual,
  required Map<String, List<bool>> invalidas,
}) {
  final uids = respuestas.keys.toList();
  final numCategorias = igual.length;

  bool valida(String uid, int i) {
    final valores = respuestas[uid]!;
    final texto = i < valores.length ? valores[i].trim() : '';
    final invalida = invalidas[uid]?[i] ?? false;
    return texto.isNotEmpty && !invalida;
  }

  return {
    for (final uid in uids)
      uid: [
        for (var i = 0; i < numCategorias; i++)
          if (!valida(uid, i))
            0
          else if (igual[i].efectivo && uids.every((u) => valida(u, i)))
            puntosIgual
          else
            puntosUnica,
      ],
  };
}

int sumar(List<int> puntos) => puntos.fold(0, (a, b) => a + b);
