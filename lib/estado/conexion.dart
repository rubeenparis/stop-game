/// D-043: indicador de conexión (REQ-063, RNF-004).
library;

import 'dart:async';

import '../dominio/constantes.dart';

/// Combina "hay red" con "los datos vienen solo de caché".
/// Sin conexión si no hay red, o si los datos llevan más de [margen]
/// viniendo solo de la caché.
class EvaluadorConexion {
  EvaluadorConexion({
    required void Function(bool hayConexion) alCambiar,
    Duration margen = margenSinConexion,
  })  : _alCambiar = alCambiar,
        _margen = margen;

  final void Function(bool) _alCambiar;
  final Duration _margen;
  bool _hayRed = true;
  bool _cacheVencida = false;
  Timer? _temporizador;
  bool _ultimo = true;

  bool get hayConexion => _hayRed && !_cacheVencida;

  void red(bool hayRed) {
    _hayRed = hayRed;
    _notificar();
  }

  void desdeCache(bool soloCache) {
    if (!soloCache) {
      _temporizador?.cancel();
      _temporizador = null;
      _cacheVencida = false;
      _notificar();
      return;
    }
    _temporizador ??= Timer(_margen, () {
      _cacheVencida = true;
      _notificar();
    });
  }

  void _notificar() {
    final actual = hayConexion;
    if (actual != _ultimo) {
      _ultimo = actual;
      _alCambiar(actual);
    }
  }

  void dispose() => _temporizador?.cancel();
}
