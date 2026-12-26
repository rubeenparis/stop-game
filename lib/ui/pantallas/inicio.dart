import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
          'Sala creada. Pasa este código al otro jugador:',
          Column(
            children: [
              SelectableText(
                partida?.codigo ?? '',
                key: const Key('codigo-sala'),
                style: tema.textTheme.displayLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 8,
                  color: tema.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                      ClipboardData(text: partida?.codigo ?? ''));
                  if (context.mounted) {
                    mostrarMensaje(context, 'Código copiado.');
                  }
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copiar código'),
              ),
              const SizedBox(height: 24),
              const Text('Esperando al otro jugador…'),
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: conexion
                    ? () async {
                        final ok = await confirmarDialogo(context,
                            titulo: '¿Cancelar la sala?',
                            texto: 'Nadie se ha unido todavía.',
                            aceptar: 'Cancelar sala');
                        if (ok && context.mounted) {
                          await ejecutar(context,
                              () => ref.read(repoPartidaProvider).cancelar(yo));
                        }
                      }
                    : null,
                child: const Text('Cancelar sala'),
              ),
            ],
          ),
        ),
      _ => (
          'Crea una sala o entra con el código que te hayan pasado',
          Column(
            children: [
              FilledButton(
                onPressed: conexion ? () => _crear(context, ref) : null,
                child: const Text('Crear sala'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: conexion ? () => _unirse(context, ref) : null,
                child: const Text('Unirse con código'),
              ),
            ],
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
        child: SingleChildScrollView(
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
          title: const Text('Nueva sala'),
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
    await ejecutar(context,
        () => ref.read(repoSalasProvider).crear(ref.read(uidProvider), rondas));
  }

  Future<void> _unirse(BuildContext context, WidgetRef ref) async {
    final codigo = await showDialog<String>(
        context: context, builder: (_) => const _DialogoCodigo());
    if (codigo == null || !context.mounted) return;
    await ejecutar(context,
        () => ref.read(repoSalasProvider).unirse(ref.read(uidProvider), codigo));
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

class _DialogoCodigo extends StatefulWidget {
  const _DialogoCodigo();

  @override
  State<_DialogoCodigo> createState() => _DialogoCodigoState();
}

class _DialogoCodigoState extends State<_DialogoCodigo> {
  final _control = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  void _aceptar() {
    final codigo = normalizarCodigo(_control.text);
    if (codigo == null) {
      setState(() => _error = 'El código tiene $longCodigo letras, sin vocales.');
      return;
    }
    Navigator.pop(context, codigo);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Unirse a una sala'),
        content: TextField(
          controller: _control,
          autofocus: true,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium,
          decoration:
              InputDecoration(hintText: 'Código', errorText: _error),
          onSubmitted: (_) => _aceptar(),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Volver')),
          FilledButton(onPressed: _aceptar, child: const Text('Unirse')),
        ],
      );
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
