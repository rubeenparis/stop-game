import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dominio/marcas.dart';
import '../../dominio/modelos.dart';
import '../../dominio/puntuacion.dart';
import '../../estado/providers.dart';
import '../chat_revision.dart';
import '../comun.dart';

/// T-045: revisión (REQ-070 … REQ-077, REQ-085).
class PantallaRevision extends ConsumerStatefulWidget {
  const PantallaRevision({super.key, required this.partida});
  final Partida partida;

  @override
  ConsumerState<PantallaRevision> createState() => _PantallaRevisionState();
}

class _PantallaRevisionState extends ConsumerState<PantallaRevision> {
  /// Mi confirmación se anuló porque cambiaron las marcas (REQ-077).
  bool _anulada = false;
  bool _chatAbierto = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.partida;
    final n = p.rondaActual;
    final c = p.categorias.length;
    final yo = ref.watch(uidProvider);
    final rival = p.rivalDe(yo)!;
    final ronda = ref.watch(rondaProvider(n)).value;
    final mias = ref.watch(respuestasProvider((n, yo, c))).value;
    final suyas = ref.watch(respuestasProvider((n, rival, c))).value;
    final conexion = ref.watch(conexionProvider);
    final tema = Theme.of(context);
    // Con el teclado abierto solo caben las palabras y el chat.
    final escribiendo = MediaQuery.viewInsetsOf(context).bottom > 0;

    ref.listen(rondaProvider(n), (antes, ahora) {
      final a = antes?.value;
      final b = ahora.value;
      if (a == null || b == null) return;
      if (b.haConfirmado(yo)) {
        setState(() => _anulada = false);
      } else if (a.haConfirmado(yo) && b.estado == EstadoRonda.revision) {
        setState(() => _anulada = true);
      }
    });

    if (ronda == null || mias == null || suyas == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final puntos = puntuar(
      respuestas: {yo: mias, rival: suyas},
      igual: ronda.igual,
      invalidas: ronda.invalidas,
    );
    final repo = ref.read(repoRondaProvider);
    final apodoYo = ref.watch(apodoProvider(yo));
    final apodoRival = ref.watch(apodoProvider(rival));
    final yoConfirme = ronda.haConfirmado(yo);
    final rivalConfirmo = ronda.haConfirmado(rival);

    Widget respuesta(String uid, String texto, int i) {
      final invalida = ronda.esInvalida(uid, i);
      final puede = puedeMarcarInvalida(respuesta: texto, igual: ronda.igual[i]);
      return Expanded(
        child: Row(
          children: [
            Expanded(
              child: Text(
                texto.trim().isEmpty ? '—' : texto,
                style: TextStyle(
                  decoration: invalida ? TextDecoration.lineThrough : null,
                  color: invalida ? tema.colorScheme.error : null,
                ),
              ),
            ),
            if (texto.trim().isNotEmpty)
              IconButton(
                tooltip: invalida ? 'Quitar "no válida"' : 'Marcar "no válida"',
                visualDensity: VisualDensity.compact,
                icon: Icon(invalida ? Icons.cancel : Icons.cancel_outlined,
                    color: invalida ? tema.colorScheme.error : null),
                onPressed: conexion && (puede || invalida)
                    ? () => ejecutar(context,
                        () => repo.alternarInvalida(n, uid, i))
                    : null,
              ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Revisión · ${ronda.letra}'),
        actions: const [MenuPartida()],
      ),
      body: Column(
        children: [
          if (!escribiendo) CabeceraMarcador(partida: p),
          if (!escribiendo) Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              'STOP de ${ref.watch(apodoProvider(ronda.paradaPor))}',
              style: tema.textTheme.titleMedium,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(child: Text('$apodoYo  (+${sumar(puntos[yo]!)})',
                    style: tema.textTheme.labelLarge)),
                const SizedBox(width: 48),
                Expanded(child: Text('$apodoRival  (+${sumar(puntos[rival]!)})',
                    style: tema.textTheme.labelLarge)),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            key: const Key('palabras'),
            child: ListView.separated(
              itemCount: c,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final igual = ronda.igual[i];
                final puedeIgual = puedeMarcarIgual(
                  respuestaA: mias[i],
                  respuestaB: suyas[i],
                  invalidaA: ronda.esInvalida(yo, i),
                  invalidaB: ronda.esInvalida(rival, i),
                );
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p.categorias[i]}  ·  ${puntos[yo]![i]} / ${puntos[rival]![i]}',
                        style: tema.textTheme.labelMedium,
                      ),
                      Row(
                        children: [
                          respuesta(yo, mias[i], i),
                          _BotonIgual(
                            estado: igual,
                            habilitado: conexion && (puedeIgual || igual.efectivo),
                            alPulsar: () =>
                                ejecutar(context, () => repo.alternarIgual(n, i)),
                            alDescartar: () => ejecutar(
                                context, () => repo.descartarSugerencia(n, i)),
                          ),
                          respuesta(rival, suyas[i], i),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          Flexible(
            key: const Key('chat'),
            flex: _chatAbierto ? 1 : 0,
            fit: _chatAbierto ? FlexFit.tight : FlexFit.loose,
            child: ChatRevision(
              ronda: ronda,
              abierto: _chatAbierto,
              escribiendo: escribiendo,
              alAlternar: () {
                FocusScope.of(context).unfocus();
                setState(() => _chatAbierto = !_chatAbierto);
              },
            ),
          ),
          if (!escribiendo) SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  if (_anulada)
                    Text(
                      'Han cambiado las marcas: tenéis que volver a confirmar.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: tema.colorScheme.error),
                    ),
                  Text(rivalConfirmo
                      ? '$apodoRival ha confirmado'
                      : 'Esperando a que $apodoRival confirme'),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: conexion && !yoConfirme
                          ? () => ejecutar(context, () => repo.confirmar(n, yo))
                          : null,
                      child: Text(yoConfirme ? 'Has confirmado' : 'Confirmar'),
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

/// "=": sugerido (borde discontinuo simulado con contorno), aceptado (relleno).
class _BotonIgual extends StatelessWidget {
  const _BotonIgual({
    required this.estado,
    required this.habilitado,
    required this.alPulsar,
    required this.alDescartar,
  });

  final EstadoIgual estado;
  final bool habilitado;
  final VoidCallback alPulsar;
  final VoidCallback alDescartar;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final boton = switch (estado) {
      EstadoIgual.aceptado => IconButton.filled(
          tooltip: 'Igual (pulsa para quitar)',
          onPressed: habilitado ? alPulsar : null,
          icon: const Icon(Icons.drag_handle)),
      EstadoIgual.sugerido => IconButton.outlined(
          tooltip: 'Sugerido como igual: pulsa para aceptar, mantén para descartar',
          onPressed: habilitado ? alPulsar : null,
          icon: Icon(Icons.drag_handle, color: tema.colorScheme.primary)),
      _ => IconButton(
          tooltip: 'Marcar como igual',
          onPressed: habilitado ? alPulsar : null,
          icon: const Icon(Icons.drag_handle)),
    };
    return SizedBox(
      width: 48,
      child: estado == EstadoIgual.sugerido && habilitado
          ? GestureDetector(onLongPress: alDescartar, child: boton)
          : boton,
    );
  }
}
