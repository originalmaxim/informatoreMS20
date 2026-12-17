import 'package:flutter/material.dart';

/// Apre la foto del prodotto a schermo intero, con pinch-to-zoom.
///
/// Si usa `showGeneralDialog` (e non `showDialog`) per avere uno sfondo nero
/// pieno e un'animazione breve di dissolvenza. `barrierDismissible: false`
/// evita di chiudere per sbaglio mentre si fa pinch: si esce dal pulsante X.
Future<void> mostraFotoProdotto(
  BuildContext context, {
  required String? url,
  required String nome,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Foto prodotto',
    barrierColor: Colors.black,
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => FotoProdottoFullscreen(url: url, nome: nome),
    transitionBuilder: (_, animazione, _, figlio) =>
        FadeTransition(opacity: animazione, child: figlio),
  );
}

class FotoProdottoFullscreen extends StatelessWidget {
  const FotoProdottoFullscreen({
    super.key,
    required this.url,
    required this.nome,
  });

  final String? url;
  final String nome;

  @override
  Widget build(BuildContext context) {
    final indirizzo = url?.trim() ?? '';

    // Barra e suggerimento stanno FUORI dall'area della foto: su web la foto
    // è un `<img>` HTML in una platform view, che il browser disegna sopra la
    // tela Flutter. Sovrapponendoli, X e testo finirebbero dietro l'immagine.
    return Material(
      color: Colors.black,
      child: SafeArea(
        child: Column(
          children: [
            // ── Nome e chiusura ─────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      nome,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Chiudi foto',
                    icon: const Icon(Icons.close_rounded),
                    color: Colors.white,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: 0.45),
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // ── Foto con pinch-to-zoom ──────────────────────────────────────
            Expanded(
              child: InteractiveViewer(
                minScale: 1,
                // 5x basta a leggere anche una foto piccola; oltre si sfoca.
                maxScale: 5,
                // `constrained` (default) dà al figlio la dimensione
                // disponibile: `BoxFit.contain` mostra la foto intera, e lo
                // zoom ingrandisce la stessa immagine.
                child: SizedBox.expand(
                  child: indirizzo.isEmpty
                      ? const _SegnapostoFoto()
                      : Image.network(
                          indirizzo,
                          fit: BoxFit.contain,
                          // Stessa scelta di `ProdottoFoto`: su web il sito
                          // aquavis.it non manda CORS, quindi l'immagine va
                          // mostrata con un <img> HTML.
                          webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
                          loadingBuilder: (_, figlio, progresso) {
                            if (progresso == null) return figlio;
                            return const Center(
                              child: CircularProgressIndicator(
                                color: Colors.white,
                              ),
                            );
                          },
                          errorBuilder: (_, _, _) => const _SegnapostoFoto(),
                        ),
                ),
              ),
            ),

            // ── Suggerimento zoom ───────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 10),
              child: Text(
                'Pizzica o trascina per ingrandire',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SegnapostoFoto extends StatelessWidget {
  const _SegnapostoFoto();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Icon(
        Icons.image_not_supported_outlined,
        size: 64,
        color: Colors.white54,
      ),
    );
  }
}
