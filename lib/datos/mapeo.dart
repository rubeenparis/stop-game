/// Conversión entre documentos de Firestore y modelos del dominio (T-010).
library;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../dominio/modelos.dart';

DateTime? _fecha(Object? v) => v is Timestamp ? v.toDate() : null;

List<String> _textos(Object? v) =>
    v is List ? v.map((e) => e as String).toList() : const [];

Map<String, bool> _mapaBool(Object? v) => v is Map
    ? v.map((k, e) => MapEntry(k as String, e as bool))
    : const {};

Map<String, int> _mapaInt(Object? v) => v is Map
    ? v.map((k, e) => MapEntry(k as String, (e as num).toInt()))
    : const {};

Partida partidaDesdeMapa(Map<String, dynamic> m, {String codigo = ''}) =>
    Partida(
      codigo: codigo,
      estado: EstadoPartida.desdeCodigo(m['estado'] as String),
      creador: m['creador'] as String,
      jugadores: _textos(m['jugadores']),
      numRondas: (m['numRondas'] as num).toInt(),
      categorias: _textos(m['categorias']),
      listos: _mapaBool(m['listos']),
      rondaActual: (m['rondaActual'] as num? ?? 0).toInt(),
      estadoRonda: m['estadoRonda'] == null
          ? null
          : EstadoRonda.desdeCodigo(m['estadoRonda'] as String),
      letrasUsadas: _textos(m['letrasUsadas']),
      marcador: _mapaInt(m['marcador']),
      salidos: _mapaBool(m['salidos']),
      canceladaPor: m['canceladaPor'] as String?,
      creadaEn: _fecha(m['creadaEn']),
    );

/// Mapa completo (sin `creadaEn`, que se escribe con serverTimestamp).
Map<String, dynamic> partidaAMapa(Partida p) => {
      'estado': p.estado.codigo,
      'creador': p.creador,
      'jugadores': p.jugadores,
      'numRondas': p.numRondas,
      'categorias': p.categorias,
      'listos': p.listos,
      'rondaActual': p.rondaActual,
      'estadoRonda': p.estadoRonda?.codigo,
      'letrasUsadas': p.letrasUsadas,
      'marcador': p.marcador,
      'salidos': p.salidos,
      'canceladaPor': p.canceladaPor,
    };

Ronda rondaDesdeMapa(Map<String, dynamic> m) => Ronda(
      numero: (m['numero'] as num).toInt(),
      letra: m['letra'] as String,
      estado: EstadoRonda.desdeCodigo(m['estado'] as String),
      inicio: _fecha(m['inicio']),
      paradaPor: m['paradaPor'] as String?,
      paradaEn: _fecha(m['paradaEn']),
      igual: (m['igual'] as List)
          .map((e) => EstadoIgual.desdeCodigo(e as String))
          .toList(),
      invalidas: (m['invalidas'] as Map).map(
        (k, v) => MapEntry(
          k as String,
          (v as List).map((e) => e as bool).toList(),
        ),
      ),
      confirmados: _mapaBool(m['confirmados']),
      puntos: m['puntos'] == null
          ? null
          : (m['puntos'] as Map).map(
              (k, v) => MapEntry(
                k as String,
                (v as List).map((e) => (e as num).toInt()).toList(),
              ),
            ),
      chat: [
        for (final e in m['chat'] as List? ?? const [])
          MensajeChat(
              de: (e as Map)['de'] as String, texto: e['texto'] as String),
      ],
    );

/// Mapa completo (sin `inicio` ni `paradaEn`, que usan serverTimestamp).
Map<String, dynamic> rondaAMapa(Ronda r) => {
      'numero': r.numero,
      'letra': r.letra,
      'estado': r.estado.codigo,
      'paradaPor': r.paradaPor,
      'igual': r.igual.map((e) => e.codigo).toList(),
      'invalidas': r.invalidas,
      'confirmados': r.confirmados,
      'puntos': r.puntos,
    };

List<String> respuestasDesdeMapa(Map<String, dynamic>? m, int numCategorias) {
  final valores = m == null ? <String>[] : _textos(m['valores']);
  return [
    for (var i = 0; i < numCategorias; i++) i < valores.length ? valores[i] : '',
  ];
}
