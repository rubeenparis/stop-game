/// Error con un mensaje en español apto para mostrar al usuario (REQ-005).
class ErrorJuego implements Exception {
  const ErrorJuego(this.mensaje);
  final String mensaje;

  @override
  String toString() => mensaje;
}

const String mensajeSinConexion =
    'No hay conexión con el servidor. Inténtalo cuando vuelva la conexión.';
const String mensajeGenerico = 'Algo ha fallado. Inténtalo de nuevo.';
