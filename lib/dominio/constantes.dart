/// Constantes del juego.
library;

/// REQ-031: 22 letras posibles (sin Ñ, K, W, X ni Y).
const List<String> letras = [
  'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'L', //
  'M', 'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'Z',
];

const int minCategorias = 1; // REQ-023
const int maxCategorias = 12; // REQ-023
const int maxLongCategoria = 24; // REQ-022
const int maxLongRespuesta = 40; // REQ-044
const int maxLongApodo = 20; // REQ-009

const int minRondas = 1; // REQ-012
const int maxRondas = 22; // REQ-012
const int rondasPorDefecto = 10; // REQ-012

/// D-032: espera tras la última pulsación antes de guardar respuestas.
const Duration debounceRespuestas = Duration(milliseconds: 500);

/// D-043: tiempo con datos solo de caché antes de mostrar "Sin conexión".
const Duration margenSinConexion = Duration(seconds: 3);
