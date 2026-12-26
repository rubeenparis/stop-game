/// D-032: guardado continuo con debounce (REQ-043, REQ-064, RNF-003).
library;

import 'dart:async';

import '../dominio/constantes.dart';
import '../registro.dart';

typedef EnviarRespuestas = Future<void> Function(List<String> valores);

class GuardadorRespuestas {
  GuardadorRespuestas({
    required List<String> iniciales,
    required EnviarRespuestas enviar,
    Duration espera = debounceRespuestas,
  })  : _valores = List.of(iniciales),
        _enviar = enviar,
        _espera = espera;

  final List<String> _valores;
  final EnviarRespuestas _enviar;
  final Duration _espera;
  Timer? _temporizador;
  bool _pendiente = false;
  bool _cerrado = false;

  List<String> get valores => List.unmodifiable(_valores);
  bool get pendiente => _pendiente;

  /// Sustituye los valores locales (p. ej. al recuperar lo del servidor).
  void reemplazar(List<String> valores) {
    for (var i = 0; i < _valores.length && i < valores.length; i++) {
      _valores[i] = valores[i];
    }
  }

  void cambiar(int categoria, String texto) {
    if (_cerrado) return;
    _valores[categoria] = texto;
    _pendiente = true;
    _temporizador?.cancel();
    _temporizador = Timer(_espera, _enviarAhora);
  }

  /// Envía ya lo pendiente (segundo plano, REQ-064).
  void vaciarYa() {
    if (_cerrado || !_pendiente) return;
    _temporizador?.cancel();
    _enviarAhora();
  }

  /// Bloquea y olvida lo pendiente (STOP del rival, REQ-056).
  void descartar() {
    _cerrado = true;
    _pendiente = false;
    _temporizador?.cancel();
  }

  /// Bloquea sin enviar (el STOP propio envía los valores él mismo).
  void bloquear() => descartar();

  void _enviarAhora() {
    if (_cerrado) return;
    _pendiente = false;
    // Sin conexión, la escritura queda en la cola del SDK: no se espera.
    unawaited(_enviar(List.of(_valores)).catchError((Object e) {
      registrar('Guardado de respuestas rechazado: $e');
    }));
  }

  void dispose() => _temporizador?.cancel();
}
