/// T-040 / D-040: raíz de la app. La pantalla depende solo del estado.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dominio/enrutado.dart';
import 'estado/providers.dart';
import 'ui/pantallas/acceso.dart';
import 'ui/pantallas/categorias.dart';
import 'ui/pantallas/entre_rondas.dart';
import 'ui/pantallas/inicio.dart';
import 'ui/pantallas/revision.dart';
import 'ui/pantallas/ronda.dart';
import 'ui/widgets/banda_sin_conexion.dart';

class StopApp extends StatelessWidget {
  const StopApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Stop!',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepOrange),
          useMaterial3: true,
        ),
        home: const Raiz(),
      );
}

class Raiz extends ConsumerWidget {
  const Raiz({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usuario = ref.watch(usuarioProvider);
    return usuario.when(
      loading: () => const _Cargando(),
      error: (_, __) => const PantallaAcceso(),
      data: (u) => u == null ? const PantallaAcceso() : const PantallaJuego(),
    );
  }
}

class PantallaJuego extends ConsumerStatefulWidget {
  const PantallaJuego({super.key});

  @override
  ConsumerState<PantallaJuego> createState() => _PantallaJuegoState();
}

class _PantallaJuegoState extends ConsumerState<PantallaJuego> {
  Pantalla? _anterior;

  @override
  Widget build(BuildContext context) {
    final yo = ref.watch(uidProvider);
    final partida = ref.watch(partidaProvider);
    final Widget cuerpo = partida.when(
      loading: () => const _Cargando(),
      error: (_, __) => const _Cargando(),
      data: (p) {
        final pantalla = pantallaPara(p, yo);
        // Si se reabre la app a mitad de ronda no se repite la cuenta atrás.
        final empiezaAhora = _anterior == Pantalla.categorias ||
            _anterior == Pantalla.entreRondas;
        _anterior = pantalla;
        return switch (pantalla) {
          Pantalla.inicioSinPartida ||
          Pantalla.inicioEsperando ||
          Pantalla.inicioUnirse =>
            PantallaInicio(pantalla: pantalla, partida: p),
          Pantalla.categorias => PantallaCategorias(partida: p!),
          // La clave por ronda crea un estado nuevo en cada ronda.
          Pantalla.ronda => PantallaRonda(
              key: ValueKey('ronda-${p!.rondaActual}'),
              partida: p,
              conCuentaAtras: empiezaAhora,
            ),
          Pantalla.revision => PantallaRevision(partida: p!),
          Pantalla.entreRondas => PantallaEntreRondas(partida: p!),
          Pantalla.fin => PantallaFinal(partida: p!),
          Pantalla.avisoCancelacion => PantallaAvisoCancelacion(partida: p!),
        };
      },
    );
    return Column(
      children: [
        const BandaSinConexion(),
        Expanded(child: cuerpo),
      ],
    );
  }
}

class _Cargando extends StatelessWidget {
  const _Cargando();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
