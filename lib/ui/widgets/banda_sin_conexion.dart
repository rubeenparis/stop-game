import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../estado/providers.dart';

/// REQ-063: indicador visible y permanente mientras no hay conexión.
class BandaSinConexion extends ConsumerWidget {
  const BandaSinConexion({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(conexionProvider)) return const SizedBox.shrink();
    final tema = Theme.of(context);
    return Material(
      color: tema.colorScheme.errorContainer,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
          child: Row(
            children: [
              Icon(Icons.cloud_off, size: 18, color: tema.colorScheme.onErrorContainer),
              const SizedBox(width: 8),
              Text('Sin conexión',
                  style: TextStyle(color: tema.colorScheme.onErrorContainer)),
            ],
          ),
        ),
      ),
    );
  }
}
