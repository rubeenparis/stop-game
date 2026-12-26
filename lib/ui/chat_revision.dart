import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dominio/constantes.dart';
import '../dominio/modelos.dart';
import '../estado/providers.dart';
import 'comun.dart';

/// Chat de la revisión. Los mensajes viven en la ronda y se borran al cerrarla.
class ChatRevision extends ConsumerStatefulWidget {
  const ChatRevision({
    super.key,
    required this.ronda,
    required this.abierto,
    required this.escribiendo,
    required this.alAlternar,
  });

  final Ronda ronda;
  final bool abierto;

  /// Con el teclado abierto se oculta la cabecera para dejar sitio.
  final bool escribiendo;
  final VoidCallback alAlternar;

  @override
  ConsumerState<ChatRevision> createState() => _ChatRevisionState();
}

class _ChatRevisionState extends ConsumerState<ChatRevision> {
  final _control = TextEditingController();
  int _vistos = 0;

  @override
  void initState() {
    super.initState();
    if (widget.abierto) _vistos = widget.ronda.chat.length;
  }

  @override
  void didUpdateWidget(ChatRevision anterior) {
    super.didUpdateWidget(anterior);
    if (widget.abierto) _vistos = widget.ronda.chat.length;
  }

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final texto = _control.text.trim();
    if (texto.isEmpty || !ref.read(conexionProvider)) return;
    _control.clear();
    final ok = await ejecutar(
        context,
        () => ref
            .read(repoRondaProvider)
            .enviarMensaje(widget.ronda.numero, ref.read(uidProvider), texto));
    // Si falla, se recupera el texto salvo que ya se esté escribiendo otro.
    if (!ok && mounted && _control.text.isEmpty) _control.text = texto;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final yo = ref.watch(uidProvider);
    final chat = widget.ronda.chat;
    final nuevos = chat.skip(_vistos).where((m) => m.de != yo).length;
    final ultimo = chat.isEmpty ? null : chat.last;

    return Material(
      color: tema.colorScheme.surfaceContainerLow,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!(widget.abierto && widget.escribiendo))
            ListTile(
              dense: true,
              leading: Badge.count(
                count: nuevos,
                isLabelVisible: nuevos > 0,
                child: const Icon(Icons.chat_bubble_outline),
              ),
              title: Text(
                widget.abierto || ultimo == null
                    ? 'Chat'
                    : '${ref.watch(apodoProvider(ultimo.de))}: ${ultimo.texto}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing:
                  Icon(widget.abierto ? Icons.expand_more : Icons.expand_less),
              onTap: widget.alAlternar,
            ),
          if (widget.abierto) ...[
            Expanded(
              child: chat.isEmpty
                  ? const Center(
                      child: Text('Se borra al terminar la revisión.'))
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: chat.length,
                      itemBuilder: (_, i) {
                        final m = chat[chat.length - 1 - i];
                        return _Burbuja(texto: m.texto, mio: m.de == yo);
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _control,
                      maxLength: maxLongMensaje,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.send,
                      decoration: const InputDecoration(
                        hintText: 'Escribe un mensaje',
                        counterText: '',
                        isDense: true,
                      ),
                      // Sin esto, enviar cerraría el teclado.
                      onEditingComplete: () {},
                      onSubmitted: (_) => _enviar(),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Enviar',
                    icon: const Icon(Icons.send),
                    onPressed: ref.watch(conexionProvider) ? _enviar : null,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Burbuja extends StatelessWidget {
  const _Burbuja({required this.texto, required this.mio});
  final String texto;
  final bool mio;

  @override
  Widget build(BuildContext context) {
    final colores = Theme.of(context).colorScheme;
    return Align(
      alignment: mio ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(
            top: 2, bottom: 2, left: mio ? 48 : 0, right: mio ? 0 : 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color:
              mio ? colores.primaryContainer : colores.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          texto,
          style: TextStyle(
              color: mio ? colores.onPrimaryContainer : colores.onSurface),
        ),
      ),
    );
  }
}
