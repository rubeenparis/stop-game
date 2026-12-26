import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dominio/constantes.dart';
import '../../dominio/modelos.dart';
import '../../dominio/validacion.dart';
import '../../estado/providers.dart';
import '../comun.dart';

/// T-043: definición de categorías (REQ-020 … REQ-026, REQ-035).
class PantallaCategorias extends ConsumerStatefulWidget {
  const PantallaCategorias({super.key, required this.partida});
  final Partida partida;

  @override
  ConsumerState<PantallaCategorias> createState() => _PantallaCategoriasState();
}

class _PantallaCategoriasState extends ConsumerState<PantallaCategorias> {
  final _nueva = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _nueva.dispose();
    super.dispose();
  }

  Future<void> _modificar(List<String> Function(List<String>) cambio) =>
      ejecutar(context,
          () => ref.read(repoPartidaProvider).modificarCategorias(cambio));

  /// Posición actual de una categoría aunque el otro jugador haya movido la
  /// lista; -1 si ya no está.
  int _posicion(List<String> l, int i, String nombre) =>
      i < l.length && l[i] == nombre ? i : l.indexOf(nombre);

  Future<void> _anadir() async {
    final texto = _nueva.text;
    final error = validarCategoria(texto) ??
        (widget.partida.categorias.length >= maxCategorias
            ? 'Máximo $maxCategorias categorías.'
            : null);
    setState(() => _error = error);
    if (error != null) return;
    _nueva.clear();
    await _modificar((l) => l.length >= maxCategorias ? l : (l..add(texto.trim())));
  }

  Future<void> _editar(int i, String actual) async {
    final control = TextEditingController(text: actual);
    final nuevo = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Editar categoría'),
        content: TextField(
            controller: control, autofocus: true, maxLength: maxLongCategoria),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: const Text('Volver')),
          FilledButton(
              onPressed: () => Navigator.pop(c, control.text),
              child: const Text('Guardar')),
        ],
      ),
    );
    if (nuevo == null || !mounted) return;
    final error = validarCategoria(nuevo);
    if (error != null) {
      mostrarMensaje(context, error);
      return;
    }
    await _modificar((l) {
      final pos = _posicion(l, i, actual);
      if (pos >= 0) l[pos] = nuevo.trim();
      return l;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.partida;
    final yo = ref.watch(uidProvider);
    final rival = p.rivalDe(yo);
    final conexion = ref.watch(conexionProvider);
    final listo = p.estaListo(yo);
    final valido = numCategoriasValido(p.categorias.length);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Categorías'),
        actions: const [MenuPartida()],
      ),
      body: Column(
        children: [
          Expanded(
            child: ReorderableListView.builder(
              itemCount: p.categorias.length,
              onReorder: conexion
                  ? (de, a) => _modificar((l) {
                        if (a > de) a -= 1;
                        final c = l.removeAt(de);
                        l.insert(a, c);
                        return l;
                      })
                  : (_, __) {},
              itemBuilder: (context, i) => ListTile(
                key: ValueKey('cat-$i-${p.categorias[i]}'),
                title: Text(p.categorias[i]),
                onTap: conexion ? () => _editar(i, p.categorias[i]) : null,
                trailing: IconButton(
                  tooltip: 'Eliminar',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: conexion
                      ? () => _modificar((l) {
                            final pos = _posicion(l, i, p.categorias[i]);
                            if (pos >= 0) l.removeAt(pos);
                            return l;
                          })
                      : null,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _nueva,
                    maxLength: maxLongCategoria,
                    decoration: InputDecoration(
                      labelText: 'Nueva categoría',
                      errorText: _error,
                    ),
                    onSubmitted: (_) => _anadir(),
                  ),
                ),
                IconButton(
                  tooltip: 'Añadir',
                  icon: const Icon(Icons.add),
                  onPressed: conexion ? _anadir : null,
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                children: [
                  Text(
                    !valido
                        ? 'Necesitáis entre $minCategorias y $maxCategorias categorías.'
                        : rival != null && p.estaListo(rival)
                            ? '${ref.watch(apodoProvider(rival))} está listo'
                            : 'Cuando estéis listos los dos, saldrá la letra.',
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: listo
                        ? OutlinedButton(
                            onPressed: conexion
                                ? () => ejecutar(context,
                                    () => ref.read(repoPartidaProvider).retirarListo(yo))
                                : null,
                            child: const Text('Esperando… (pulsa para no estar listo)'),
                          )
                        : FilledButton(
                            onPressed: conexion && valido
                                ? () => ejecutar(context,
                                    () => ref.read(repoPartidaProvider).pulsarListo(yo))
                                : null,
                            child: const Text('Listo'),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
