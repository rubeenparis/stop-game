/// Modelos inmutables del dominio (D-012 … D-016). Sin dependencias de Firebase.
library;

/// D-020: estados de la partida.
enum EstadoPartida {
  creada('creada'),
  categorias('categorias'),
  enCurso('en_curso'),
  terminada('terminada'),
  cancelada('cancelada');

  const EstadoPartida(this.codigo);
  final String codigo;

  static EstadoPartida desdeCodigo(String codigo) =>
      values.firstWhere((e) => e.codigo == codigo);
}

/// D-021: estados de la ronda.
enum EstadoRonda {
  jugando('jugando'),
  revision('revision'),
  cerrada('cerrada');

  const EstadoRonda(this.codigo);
  final String codigo;

  static EstadoRonda desdeCodigo(String codigo) =>
      values.firstWhere((e) => e.codigo == codigo);
}

/// D-015: estado de la marca "igual" de una categoría.
enum EstadoIgual {
  no('no'),
  sugerido('sugerido'),
  aceptado('aceptado'),
  descartado('descartado');

  const EstadoIgual(this.codigo);
  final String codigo;

  /// Una sugerencia no descartada cuenta como "igual" (REQ-072).
  bool get efectivo => this == sugerido || this == aceptado;

  static EstadoIgual desdeCodigo(String codigo) =>
      values.firstWhere((e) => e.codigo == codigo);
}

/// Documento `salas/{codigo}`: una partida entre dos jugadores.
class Partida {
  const Partida({
    required this.estado,
    required this.creador,
    required this.jugadores,
    required this.numRondas,
    this.codigo = '',
    this.categorias = const [],
    this.listos = const {},
    this.rondaActual = 0,
    this.estadoRonda,
    this.letrasUsadas = const [],
    this.marcador = const {},
    this.salidos = const {},
    this.canceladaPor,
    this.creadaEn,
  });

  /// Identificador de la sala, que se comparte para que entre el rival.
  final String codigo;
  final EstadoPartida estado;
  final String creador;
  final List<String> jugadores;
  final int numRondas;
  final List<String> categorias;
  final Map<String, bool> listos;
  final int rondaActual;
  final EstadoRonda? estadoRonda;
  final List<String> letrasUsadas;
  final Map<String, int> marcador;
  final Map<String, bool> salidos;
  final String? canceladaPor;
  final DateTime? creadaEn;

  bool participa(String uid) => jugadores.contains(uid);

  /// El otro jugador, o null si aún no se ha unido.
  String? rivalDe(String uid) {
    for (final j in jugadores) {
      if (j != uid) return j;
    }
    return null;
  }

  bool estaListo(String uid) => listos[uid] ?? false;
  bool haSalido(String uid) => salidos[uid] ?? false;
  int puntosDe(String uid) => marcador[uid] ?? 0;

  /// Letra de la ronda [n] en esta partida, o null si no se ha jugado.
  String? letraDe(int n) =>
      n >= 1 && n <= letrasUsadas.length ? letrasUsadas[n - 1] : null;
  bool get esUltimaRonda => rondaActual >= numRondas;
  bool get activa =>
      estado != EstadoPartida.terminada && estado != EstadoPartida.cancelada;
}

/// D-015: documento `salas/{codigo}/rondas/{n}`.
class Ronda {
  const Ronda({
    required this.numero,
    required this.letra,
    required this.estado,
    required this.igual,
    required this.invalidas,
    this.inicio,
    this.paradaPor,
    this.paradaEn,
    this.confirmados = const {},
    this.puntos,
    this.chat = const [],
  });

  final int numero;
  final String letra;
  final EstadoRonda estado;
  final DateTime? inicio;
  final String? paradaPor;
  final DateTime? paradaEn;
  final List<EstadoIgual> igual;
  final Map<String, List<bool>> invalidas;
  final Map<String, bool> confirmados;
  final Map<String, List<int>>? puntos;

  /// Mensajes de la revisión; desaparecen al cerrar la ronda.
  final List<MensajeChat> chat;

  bool haConfirmado(String uid) => confirmados[uid] ?? false;
  bool esInvalida(String uid, int categoria) =>
      invalidas[uid]?[categoria] ?? false;
}

class MensajeChat {
  const MensajeChat({required this.de, required this.texto});
  final String de;
  final String texto;
}
