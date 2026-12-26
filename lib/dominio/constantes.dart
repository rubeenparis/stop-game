/// Constantes del juego.
library;

/// REQ-031: 22 letras posibles (sin Ñ, K, W, X ni Y).
const List<String> letras = [
  'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'L', //
  'M', 'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'Z',
];

/// Código de sala: sin vocales (no forma palabras) ni letras que se confundan.
const String letrasCodigo = 'BCDFGHJKLMNPQRSTVWXZ';
const int longCodigo = 4;

const int minCategorias = 1; // REQ-023
const int maxCategorias = 12; // REQ-023
const int maxLongCategoria = 24; // REQ-022
const int maxLongRespuesta = 40; // REQ-044
const int maxLongApodo = 20; // REQ-009

/// Chat de la revisión. El máximo de mensajes está también en `firestore.rules`.
const int maxLongMensaje = 200;
const int maxMensajesChat = 200;

const int minRondas = 1; // REQ-012
const int maxRondas = 22; // REQ-012
const int rondasPorDefecto = 10; // REQ-012

/// REQ-038: cuenta atrás antes de mostrar la letra de cada ronda.
const int segundosCuentaAtras = 3;

/// REQ-050: tras este tiempo se puede pulsar STOP con casillas vacías.
/// El mismo valor está en `firestore.rules` (función `parar`).
const int segundosParaStop = 10;

/// D-032: espera tras la última pulsación antes de guardar respuestas.
const Duration debounceRespuestas = Duration(milliseconds: 500);

/// D-043: tiempo con datos solo de caché antes de mostrar "Sin conexión".
const Duration margenSinConexion = Duration(seconds: 3);
