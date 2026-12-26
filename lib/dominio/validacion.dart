/// Validaciones de texto (REQ-009, REQ-022, REQ-023, REQ-044).
library;

import 'dart:math';

import 'constantes.dart';

String generarCodigo(Random random) => [
      for (var i = 0; i < longCodigo; i++)
        letrasCodigo[random.nextInt(letrasCodigo.length)],
    ].join();

/// Código en mayúsculas y sin espacios, o null si no puede ser un código.
String? normalizarCodigo(String texto) {
  final t = texto.replaceAll(RegExp(r'\s'), '').toUpperCase();
  final valido =
      t.length == longCodigo && t.split('').every(letrasCodigo.contains);
  return valido ? t : null;
}

String? validarCategoria(String texto) {
  final t = texto.trim();
  if (t.isEmpty) return 'La categoría no puede estar vacía.';
  if (t.length > maxLongCategoria) {
    return 'Máximo $maxLongCategoria caracteres.';
  }
  return null;
}

String? validarApodo(String texto) {
  final t = texto.trim();
  if (t.isEmpty) return 'El apodo no puede estar vacío.';
  if (t.length > maxLongApodo) return 'Máximo $maxLongApodo caracteres.';
  return null;
}

bool numCategoriasValido(int n) => n >= minCategorias && n <= maxCategorias;

bool numRondasValido(int n) => n >= minRondas && n <= maxRondas;

/// REQ-050/REQ-051: STOP solo con todas las categorías rellenas.
bool todasRellenas(List<String> valores) =>
    valores.isNotEmpty && valores.every((v) => v.trim().isNotEmpty);

/// Nombre de pila a partir del nombre completo de Google (REQ-008).
String apodoInicial(String? nombreCompleto) {
  final partes = (nombreCompleto ?? '').trim().split(RegExp(r'\s+'));
  final pila = partes.isEmpty ? '' : partes.first;
  if (pila.isEmpty) return 'Jugador';
  return pila.length > maxLongApodo ? pila.substring(0, maxLongApodo) : pila;
}
