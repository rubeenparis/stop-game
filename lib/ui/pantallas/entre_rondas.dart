import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dominio/modelos.dart';
import '../../dominio/puntuacion.dart';
import '../../estado/providers.dart';
import '../comun.dart';

/// T-046: puntos de la ronda, marcador y "Listo" (REQ-084, REQ-035).
class PantallaEntreRondas extends ConsumerWidget {
  const PantallaEntreRondas({super.key, required this.partida});
  final Partida partida;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = partida;
    final yo = ref.watch(uidProvider);
    final rival = p.rivalDe(yo)!;
    final ronda = ref.watch(rondaProvider(p.rondaActual)).value;
    final conexion = ref.watch(conexionProvider);
    final listo = p.estaListo(yo);
    final tema = Theme.of(context);
    final puntos = ronda?.puntos;

    return Scaffold(
      appBar: AppBar(
        title: Text('Fin de la ronda ${p.rondaActual}'),
        actions: const [MenuPartida()],
      ),
      body: Column(
        children: [
          CabeceraMarcador(partida: p),
          const SizedBox(height: 24),
          if (puntos != null) ...[
            Text('Esta ronda (${ronda!.letra})', style: tema.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('${ref.watch(apodoProvider(yo))}: +${sumar(puntos[yo] ?? const [])}',
                style: tema.textTheme.headlineSmall),
            Text('${ref.watch(apodoProvider(rival))}: +${sumar(puntos[rival] ?? const [])}',
                style: tema.textTheme.headlineSmall),
          ],
          const Spacer(),
          Text(p.estaListo(rival)
              ? '${ref.watch(apodoProvider(rival))} está listo'
              : 'Siguiente: ronda ${p.rondaActual + 1} de ${p.numRondas}'),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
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
                        onPressed: conexion
                            ? () => ejecutar(context,
                                () => ref.read(repoPartidaProvider).pulsarListo(yo))
                            : null,
                        child: const Text('Listo'),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// T-046: pantalla final (REQ-090, REQ-091).
class PantallaFinal extends ConsumerWidget {
  const PantallaFinal({super.key, required this.partida});
  final Partida partida;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = partida;
    final yo = ref.watch(uidProvider);
    final rival = p.rivalDe(yo)!;
    final tema = Theme.of(context);
    final mios = p.puntosDe(yo);
    final suyos = p.puntosDe(rival);
    final apodoYo = ref.watch(apodoProvider(yo));
    final apodoRival = ref.watch(apodoProvider(rival));
    final resultado = mios == suyos
        ? 'Empate'
        : 'Gana ${mios > suyos ? apodoYo : apodoRival}';

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Fin de la partida', style: tema.textTheme.titleLarge),
                const SizedBox(height: 16),
                Text(resultado, style: tema.textTheme.displaySmall),
                const SizedBox(height: 24),
                Text('$apodoYo: $mios', style: tema.textTheme.headlineSmall),
                Text('$apodoRival: $suyos', style: tema.textTheme.headlineSmall),
                const SizedBox(height: 32),
                FilledButton(
                  onPressed: () => ejecutar(
                      context, () => ref.read(repoPartidaProvider).salir(yo)),
                  child: const Text('Salir'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
