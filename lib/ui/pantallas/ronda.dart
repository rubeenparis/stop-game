import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../datos/errores.dart';
import '../../datos/repositorio_ronda.dart';
import '../../dominio/constantes.dart';
import '../../dominio/modelos.dart';
import '../../dominio/validacion.dart';
import '../../estado/guardador_respuestas.dart';
import '../../estado/providers.dart';
import '../comun.dart';

/// T-044: ronda y STOP (REQ-040 … REQ-059, REQ-064, RNF-001).
class PantallaRonda extends ConsumerStatefulWidget {
  const PantallaRonda({
    super.key,
    required this.partida,
    this.conCuentaAtras = false,
  });
  final Partida partida;

  /// REQ-038: solo cuando la ronda acaba de empezar.
  final bool conCuentaAtras;

  @override
  ConsumerState<PantallaRonda> createState() => _PantallaRondaState();
}

class _PantallaRondaState extends ConsumerState<PantallaRonda> {
  late final int _n = widget.partida.rondaActual;
  late final int _c = widget.partida.categorias.length;
  late final List<TextEditingController> _controles =
      List.generate(_c, (_) => TextEditingController());
  late GuardadorRespuestas _guardador;
  late final AppLifecycleListener _ciclo;
  bool _bloqueado = false;
  bool _cargado = false;

  /// Segundos de juego; negativos durante la cuenta atrás. Se cuentan en el
  /// móvil desde que ve la ronda, así nunca van por delante del servidor.
  late int _segundos = widget.conCuentaAtras ? -segundosCuentaAtras : 0;
  late final Timer _reloj;

  bool get _enCuentaAtras => _segundos < 0;
  bool get _tiempoCumplido => _segundos >= segundosParaStop;

  @override
  void initState() {
    super.initState();
    _reloj = Timer.periodic(const Duration(seconds: 1), (reloj) {
      setState(() => _segundos++);
      if (_tiempoCumplido) reloj.cancel();
    });
    final yo = ref.read(uidProvider);
    final repo = ref.read(repoRondaProvider);
    _guardador = _crearGuardador(List.filled(_c, ''));
    // REQ-064: al pasar a segundo plano se envía lo pendiente.
    _ciclo = AppLifecycleListener(
      onInactive: () => _guardador.vaciarYa(),
      onHide: () => _guardador.vaciarYa(),
      onPause: () => _guardador.vaciarYa(),
    );
    // REQ-061: recuperar lo escrito (caché local o servidor).
    repo.leerRespuestas(_n, yo, _c).then((valores) {
      if (!mounted) return;
      _guardador.reemplazar(valores);
      for (var i = 0; i < _c; i++) {
        if (_controles[i].text.isEmpty) _controles[i].text = valores[i];
      }
      setState(() => _cargado = true);
    }, onError: (_) {
      if (mounted) setState(() => _cargado = true);
    });
  }

  @override
  void dispose() {
    _reloj.cancel();
    // REQ-056 / REQ-057: si se sale porque la ronda terminó, lo pendiente
    // no cuenta (política estricta).
    _guardador.descartar();
    _guardador.dispose();
    _ciclo.dispose();
    for (final c in _controles) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> get _valores => [for (final c in _controles) c.text];

  Future<void> _stop() async {
    // RNF-001: bloqueo local inmediato, sin esperar a la red.
    setState(() => _bloqueado = true);
    _guardador.bloquear();
    final yo = ref.read(uidProvider);
    try {
      final r = await ref.read(repoRondaProvider).parar(
          _n, yo, _valores,
          tiempoCumplido: _tiempoCumplido);
      if (r == ResultadoStop.perdido && mounted) {
        mostrarMensaje(context, 'El STOP lo ganó el otro jugador.');
      }
    } on ErrorJuego catch (e) {
      // REQ-059: sin conexión no hay STOP; se desbloquea.
      if (!mounted) return;
      mostrarMensaje(context, e.mensaje);
      setState(() => _bloqueado = false);
      _guardador = _crearGuardador(_valores);
    }
  }

  GuardadorRespuestas _crearGuardador(List<String> iniciales) {
    final yo = ref.read(uidProvider);
    final repo = ref.read(repoRondaProvider);
    return GuardadorRespuestas(
      iniciales: iniciales,
      enviar: (v) => repo.guardarRespuestas(_n, yo, v),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.partida;
    final ronda = ref.watch(rondaProvider(_n)).value;
    final conexion = ref.watch(conexionProvider);
    final tema = Theme.of(context);
    // REQ-050, REQ-051: todo relleno o 10 segundos, lo que pase primero.
    final puedeStop = !_bloqueado &&
        conexion &&
        _cargado &&
        !_enCuentaAtras &&
        (_tiempoCumplido || todasRellenas(_valores));

    return Scaffold(
      appBar: AppBar(
        title: Text(_enCuentaAtras ? '¡Preparados!' : '¡A jugar!'),
        actions: const [MenuPartida()],
      ),
      body: Column(
        children: [
          CabeceraMarcador(partida: p),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              _enCuentaAtras
                  ? '${-_segundos}'
                  : p.letraDe(_n) ?? ronda?.letra ?? '…',
              key: const Key('letra'),
              style: tema.textTheme.displayLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: _enCuentaAtras
                    ? tema.colorScheme.outline
                    : tema.colorScheme.primary,
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _c,
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _controles[i],
                  enabled: !_bloqueado && _cargado && !_enCuentaAtras,
                  maxLength: maxLongRespuesta,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction:
                      i == _c - 1 ? TextInputAction.done : TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: p.categorias[i],
                    counterText: '',
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (texto) {
                    _guardador.cambiar(i, texto);
                    setState(() {});
                  },
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                height: 56,
                child: FilledButton(
                  key: const Key('boton-stop'),
                  style: FilledButton.styleFrom(
                      backgroundColor: tema.colorScheme.error),
                  onPressed: puedeStop ? _stop : null,
                  child: Text(
                    _bloqueado
                        ? 'STOP enviado'
                        : !conexion
                            ? 'STOP (sin conexión)'
                            : puedeStop || _enCuentaAtras
                                ? 'STOP'
                                : 'STOP en ${segundosParaStop - _segundos} s',
                    style: const TextStyle(fontSize: 20),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
