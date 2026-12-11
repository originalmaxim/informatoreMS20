import 'package:flutter/material.dart';

/// Foto del prodotto scaricata dall'`urlfoto` del catalogo.
///
/// In elenco è quadrata e ritagliata (`BoxFit.cover`), nel dettaglio è più
/// grande e intera (`BoxFit.contain`). Se l'URL manca o l'immagine non si
/// carica resta un riquadro neutro con un'icona: la riga non salta di altezza.
///
/// **Web e CORS**: `aquavis.it` non manda `Access-Control-Allow-Origin`, e
/// Flutter web (CanvasKit) scarica i byte via XHR per disegnare l'immagine:
/// senza quell'header il fetch fallisce e resterebbe il segnaposto. Con
/// `WebHtmlElementStrategy.prefer` l'immagine viene mostrata da un `<img>`
/// HTML in una platform view, che il browser carica anche cross-origin.
/// Su desktop/mobile il parametro è ignorato: si usa il normale `Image.network`.
class ProdottoFoto extends StatelessWidget {
  const ProdottoFoto({
    super.key,
    required this.url,
    required this.height,
    this.width,
    this.fit = BoxFit.cover,
    this.borderRadius = 12,
  });

  final String? url;
  final double height;
  final double? width;
  final BoxFit fit;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final indirizzo = url?.trim() ?? '';

    Widget segnaposto() => Center(
          child: Icon(
            Icons.image_not_supported_outlined,
            size: height * 0.3,
            color: cs.onSurfaceVariant.withValues(alpha: 0.5),
          ),
        );

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: width,
        height: height,
        color: cs.surfaceContainerHighest,
        child: indirizzo.isEmpty
            ? segnaposto()
            : Image.network(
                indirizzo,
                width: width,
                height: height,
                fit: fit,
                webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
                errorBuilder: (_, _, _) => segnaposto(),
              ),
      ),
    );
  }
}
