/// Utilidades de interfaz compartidas.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../datos/errores.dart';
import '../dominio/modelos.dart';
import '../estado/providers.dart';
import '../registro.dart';

/// Ejecuta una acción y muestra los errores en un SnackBar (REQ-005).
Future<bool> ejecutar(BuildContext context, Future<void> Function() accion) async {
  try {
    await accion();
    return true;
  } on ErrorJuego catch (e) {
    if (context.mounted) mostrarMensaje(context, e.mensaje);
  } catch (e) {
    registrar('Error inesperado: $e');
    if (context.mounted) mostrarMensaje(context, mensajeGenerico);
  }
  return false;
}

void mostrarMensaje(BuildContext context, String texto) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(texto)));
}

Future<bool> confirmarDialogo(
  BuildContext context, {
  required String titulo,
  required String texto,
  required String aceptar,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(titulo),
      content: Text(texto),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Volver')),
        FilledButton(
            onPressed: () => Navigator.pop(c, true), child: Text(aceptar)),
      ],
    ),
  );
  return r ?? false;
}

/// REQ-016: menú con "Cancelar partida" para las pantallas de partida.
class MenuPartida extends ConsumerWidget {
  const MenuPartida({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conexion = ref.watch(conexionProvider);
    return PopupMenuButton<String>(
      onSelected: (_) async {
        final ok = await confirmarDialogo(
          context,
          titulo: '¿Cancelar la partida?',
          texto: 'Se perderá el marcador y la partida terminará para los dos.',
          aceptar: 'Cancelar partida',
        );
        if (!ok || !context.mounted) return;
        await ejecutar(context,
            () => ref.read(repoPartidaProvider).cancelar(ref.read(uidProvider)));
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'cancelar',
          enabled: conexion,
          child: const Text('Cancelar partida'),
        ),
      ],
    );
  }
}

/// REQ-086: marcador acumulado y número de ronda.
class CabeceraMarcador extends ConsumerWidget {
  const CabeceraMarcador({super.key, required this.partida});

  final Partida partida;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final yo = ref.watch(uidProvider);
    final rival = partida.rivalDe(yo);
    final tema = Theme.of(context);
    return Container(
      color: tema.colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${ref.watch(apodoProvider(yo))} ${partida.puntosDe(yo)}  ·  '
              '${ref.watch(apodoProvider(rival))} ${rival == null ? 0 : partida.puntosDe(rival)}',
              style: tema.textTheme.titleSmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text('Ronda ${partida.rondaActual}/${partida.numRondas}',
              style: tema.textTheme.titleSmall),
        ],
      ),
    );
  }
}
