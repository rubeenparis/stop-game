/// D-050 / REQ-071: normalización usada solo para SUGERIR coincidencias.
library;

import 'modelos.dart';

const Map<String, String> _sinTilde = {
  'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', //
};

final RegExp _ignorados = RegExp(r"[\s\-.'’]");

/// Minúsculas, sin tildes de á/é/í/ó/ú y sin espacios, guiones, puntos ni
/// apóstrofos. Conserva ñ y ü.
String normalizar(String texto) {
  final minusculas = texto.trim().toLowerCase();
  final buffer = StringBuffer();
  for (final rune in minusculas.runes) {
    final c = String.fromCharCode(rune);
    buffer.write(_sinTilde[c] ?? c);
  }
  return buffer.toString().replaceAll(_ignorados, '');
}

/// D-033: sugerencias de "igual" al pasar a revisión.
List<EstadoIgual> sugerirIguales(List<String> a, List<String> b) {
  assert(a.length == b.length);
  return [
    for (var i = 0; i < a.length; i++)
      _coinciden(a[i], b[i]) ? EstadoIgual.sugerido : EstadoIgual.no,
  ];
}

bool _coinciden(String a, String b) {
  final na = normalizar(a);
  final nb = normalizar(b);
  return na.isNotEmpty && na == nb;
}
