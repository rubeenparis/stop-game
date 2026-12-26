/// D-053: qué marcas se pueden hacer en la revisión (REQ-073 … REQ-075).
library;

import 'modelos.dart';

bool _vacia(String s) => s.trim().isEmpty;

/// "=" exige las dos respuestas no vacías y ninguna marcada "no válida".
bool puedeMarcarIgual({
  required String respuestaA,
  required String respuestaB,
  required bool invalidaA,
  required bool invalidaB,
}) =>
    !_vacia(respuestaA) && !_vacia(respuestaB) && !invalidaA && !invalidaB;

/// "✗" exige respuesta no vacía y que la categoría no sea "igual" efectivo.
bool puedeMarcarInvalida({
  required String respuesta,
  required EstadoIgual igual,
}) =>
    !_vacia(respuesta) && !igual.efectivo;

/// Siguiente estado al pulsar "=" sobre una categoría.
///
/// - sugerido → aceptado (aceptar la sugerencia).
/// - aceptado → descartado (quitar).
/// - no / descartado → aceptado (marcar).
EstadoIgual alternarIgual(EstadoIgual actual) => switch (actual) {
      EstadoIgual.sugerido => EstadoIgual.aceptado,
      EstadoIgual.aceptado => EstadoIgual.descartado,
      EstadoIgual.no || EstadoIgual.descartado => EstadoIgual.aceptado,
    };
