/// D-045 / REQ-111: logs solo en depuración. Nunca registrar correos,
/// apodos ni respuestas.
library;

import 'package:flutter/foundation.dart';

void registrar(String mensaje) {
  if (kReleaseMode) return;
  debugPrint('[stop] $mensaje');
}
