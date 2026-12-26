import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../datos/errores.dart';
import '../../estado/providers.dart';

/// T-041: pantalla de acceso (REQ-001 … REQ-006).
class PantallaAcceso extends ConsumerStatefulWidget {
  const PantallaAcceso({super.key});

  @override
  ConsumerState<PantallaAcceso> createState() => _PantallaAccesoState();
}

class _PantallaAccesoState extends ConsumerState<PantallaAcceso> {
  bool _cargando = false;
  String? _error;

  Future<void> _entrar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      await ref.read(repoAuthProvider).entrar();
    } on ErrorJuego catch (e) {
      _error = e.mensaje;
    } catch (_) {
      _error = mensajeGenerico;
    }
    if (mounted) setState(() => _cargando = false);
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Stop!', style: tema.textTheme.displayLarge),
                const SizedBox(height: 48),
                FilledButton.icon(
                  onPressed: _cargando ? null : _entrar,
                  icon: const Icon(Icons.login),
                  label: const Text('Entrar con Google'),
                ),
                const SizedBox(height: 24),
                if (_cargando) const CircularProgressIndicator(),
                if (_error != null)
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: tema.colorScheme.error),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
