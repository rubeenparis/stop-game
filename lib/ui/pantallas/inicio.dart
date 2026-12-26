import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dominio/constantes.dart';
import '../../dominio/enrutado.dart';
import '../../dominio/modelos.dart';
import '../../dominio/validacion.dart';
import '../../estado/providers.dart';
import '../comun.dart';

/// T-042: pantalla de inicio (REQ-007 … REQ-012, REQ-016).
class PantallaInicio extends ConsumerWidget {
  const PantallaInicio({super.key, required this.pantalla, this.partida});

  final Pantalla pantalla;
  final Partida? partida;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final yo = ref.watch(uidProvider);
    final conexion = ref.watch(conexionProvider);
    final tema = Theme.of(context);

    final (String estado, Widget accion) = switch (pantalla) {
      Pantalla.inicioEsperando => (
          'Partida creada, esperando al otro jugador',
          OutlinedButton(
            onPressed: conexion
                ? () async {
                    final ok = await confirmarDialogo(context,
                        titulo: '¿Cancelar la partida?',
                        texto: 'Nadie se ha unido todavía.',
                        aceptar: 'Cancelar partida');
                    if (ok && context.mounted) {
                      await ejecutar(context,
                          () => ref.read(repoPartidaProvider).cancelar(yo));
                    }
                  }
                : null,
            child: const Text('Cancelar partida'),
          ),
        ),
      Pantalla.inicioUnirse => (
          '${ref.watch(apodoProvider(partida?.creador))} ha creado una partida '
              'de ${partida?.numRondas} rondas',
          FilledButton(
            onPressed: conexion
                ? () => ejecutar(
                    context, () => ref.read(repoPartidaProvider).unirse(yo))
                : null,
            child: const Text('Unirse'),
          ),
        ),
      _ => (
          'No hay partida',
          FilledButton(
            onPressed: conexion ? () => _crear(context, ref) : null,
            child: const Text('Crear partida'),
          ),
        ),
    };

    return Scaffold(
      appBar: AppBar(
        title: Text('Hola, ${ref.watch(apodoProvider(yo))}'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (opcion) {
              if (opcion == 'apodo') _cambiarApodo(context, ref);
              if (opcion == 'salir') ref.read(repoAuthProvider).salir();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'apodo', child: Text('Cambiar apodo')),
              PopupMenuItem(value: 'salir', child: Text('Cerrar sesión')),
            ],
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Stop!', style: tema.textTheme.displayMedium),
              const SizedBox(height: 32),
              Text(estado,
                  textAlign: TextAlign.center,
                  style: tema.textTheme.titleMedium),
              const SizedBox(height: 24),
              accion,
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _crear(BuildContext context, WidgetRef ref) async {
    var rondas = rondasPorDefecto;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) => AlertDialog(
          title: const Text('Nueva partida'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$rondas rondas',
                  style: Theme.of(c).textTheme.headlineSmall),
              Slider(
                value: rondas.toDouble(),
                min: minRondas.toDouble(),
                max: maxRondas.toDouble(),
                divisions: maxRondas - minRondas,
                label: '$rondas',
                onChanged: (v) => setState(() => rondas = v.round()),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Volver')),
            FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Crear')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    await ejecutar(context, () async {
      final categorias =
          await ref.read(repoJugadoresProvider).ultimasCategorias();
      await ref
          .read(repoPartidaProvider)
          .crear(ref.read(uidProvider), rondas, categorias);
    });
  }

  Future<void> _cambiarApodo(BuildContext context, WidgetRef ref) async {
    final yo = ref.read(uidProvider);
    final control = TextEditingController(text: ref.read(apodoProvider(yo)));
    final nuevo = await showDialog<String>(
      context: context,
      builder: (c) => _DialogoApodo(control: control),
    );
    if (nuevo == null || !context.mounted) return;
    await ejecutar(
        context, () => ref.read(repoJugadoresProvider).guardarApodo(yo, nuevo));
  }
}

class _DialogoApodo extends StatefulWidget {
  const _DialogoApodo({required this.control});
  final TextEditingController control;

  @override
  State<_DialogoApodo> createState() => _DialogoApodoState();
}

class _DialogoApodoState extends State<_DialogoApodo> {
  String? _error;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Cambiar apodo'),
        content: TextField(
          controller: widget.control,
          autofocus: true,
          maxLength: maxLongApodo,
          decoration: InputDecoration(errorText: _error),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Volver')),
          FilledButton(
            onPressed: () {
              final error = validarApodo(widget.control.text);
              if (error != null) {
                setState(() => _error = error);
                return;
              }
              Navigator.pop(context, widget.control.text.trim());
            },
            child: const Text('Guardar'),
          ),
        ],
      );
}

/// REQ-017: aviso al otro jugador cuando se cancela la partida.
class PantallaAvisoCancelacion extends ConsumerWidget {
  const PantallaAvisoCancelacion({super.key, required this.partida});
  final Partida partida;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${ref.watch(apodoProvider(partida.canceladaPor))} ha cancelado la partida',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => ejecutar(context,
                      () => ref.read(repoPartidaProvider).salir(ref.read(uidProvider))),
                  child: const Text('Aceptar'),
                ),
              ],
            ),
          ),
        ),
      );
}
