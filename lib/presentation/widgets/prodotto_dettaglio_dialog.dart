import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:informatoreMS20/core/models/prodotto.dart';
import 'package:informatoreMS20/presentation/widgets/prodotto_foto.dart';
import 'package:informatoreMS20/presentation/widgets/prodotto_foto_fullscreen.dart';
import 'package:informatoreMS20/presentation/widgets/prodotto_prezzo.dart';

/// Apre la finestra con tutti i dati di un articolo: foto grande, prezzo,
/// disponibilità, varianti e la descrizione per esteso.
Future<void> mostraProdottoDettaglio(
  BuildContext context,
  Prodotto prodotto, {
  String? categoria,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => ProdottoDettaglioDialog(
      prodotto: prodotto,
      categoria: categoria,
    ),
  );
}

class ProdottoDettaglioDialog extends StatelessWidget {
  const ProdottoDettaglioDialog({
    super.key,
    required this.prodotto,
    this.categoria,
  });

  final Prodotto prodotto;
  final String? categoria;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final testo = Theme.of(context).textTheme;
    final descrizione = prodotto.descrizione?.trim() ?? '';
    final link = uriProdotto(prodotto.url);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Intestazione ────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        prodotto.nome,
                        style: testo.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Chiudi',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Foto intera, non ritagliata: è il dettaglio. Toccandola
                    // si apre a schermo intero con pinch-to-zoom.
                    _FotoProdottoToccabile(prodotto: prodotto),
                    const SizedBox(height: 16),

                    if ((categoria ?? '').isNotEmpty) ...[
                      Text(
                        categoria!.toUpperCase(),
                        style: testo.labelSmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],

                    PrezzoProdotto(prodotto: prodotto, grande: true),
                    const SizedBox(height: 8),
                    _Disponibilita(disponibile: prodotto.disponibile),

                    if (link != null) ...[
                      const SizedBox(height: 12),
                      _LinkProdotto(uri: link),
                    ],

                    if (prodotto.variantiPerAttributo.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Text(
                        'Varianti',
                        style: testo.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final voce
                          in prodotto.variantiPerAttributo.entries) ...[
                        Text(
                          voce.key,
                          style: testo.labelMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final valore in voce.value)
                              Chip(
                                label: Text(valore),
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
                    ],

                    if (descrizione.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        'Descrizione',
                        style: testo.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        descrizione,
                        style: testo.bodyMedium?.copyWith(height: 1.45),
                      ),
                    ],

                    const SizedBox(height: 18),
                    Text(
                      'Cod. ${prodotto.sku}',
                      style: testo.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Chiudi ──────────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Chiudi'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Trasforma il campo `url` del catalogo in un link apribile.
///
/// Accetta solo `http`/`https` e aggiunge `https://` quando manca lo schema,
/// così un valore senza prefisso non diventa un link relativo all'app.
Uri? uriProdotto(String? url) {
  final grezzo = url?.trim() ?? '';
  if (grezzo.isEmpty) return null;
  final haSchema = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.\-]*:').hasMatch(grezzo);
  final uri = Uri.tryParse(haSchema ? grezzo : 'https://$grezzo');
  if (uri == null || !uri.hasAuthority) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  return uri;
}

/// Link alla pagina del prodotto sul sito: apre il browser di sistema.
class _LinkProdotto extends StatelessWidget {
  const _LinkProdotto({required this.uri});

  final Uri uri;

  Future<void> _apri(BuildContext context) async {
    bool aperto;
    try {
      // `externalApplication` = browser di sistema; su web apre una nuova
      // scheda del browser (il plugin ignora la modalità e usa window.open).
      aperto = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
    } on Exception {
      aperto = false;
    }
    if (aperto || !context.mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Impossibile aprire il link.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      link: true,
      child: Tooltip(
        message: uri.toString(),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _apri(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Row(
              children: [
                Icon(Icons.open_in_new_rounded, size: 16, color: cs.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    uri.toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: cs.primary,
                      decoration: TextDecoration.underline,
                      decorationColor: cs.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Foto della scheda dettaglio: se il catalogo ha un URL, toccandola si apre
/// a schermo intero con pinch-to-zoom. L'icona in basso a destra è solo un
/// indizio (non intercetta il tocco).
class _FotoProdottoToccabile extends StatelessWidget {
  const _FotoProdottoToccabile({required this.prodotto});

  final Prodotto prodotto;

  @override
  Widget build(BuildContext context) {
    final foto = ProdottoFoto(
      url: prodotto.urlfoto,
      height: 240,
      width: double.infinity,
      fit: BoxFit.contain,
      borderRadius: 16,
    );
    if ((prodotto.urlfoto ?? '').trim().isEmpty) return foto;

    return Semantics(
      button: true,
      label: 'Apri la foto a schermo intero',
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => mostraFotoProdotto(
          context,
          url: prodotto.urlfoto,
          nome: prodotto.nome,
        ),
        child: Stack(
          children: [
            foto,
            Positioned(
              right: 10,
              bottom: 10,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.zoom_out_map_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Disponibilita extends StatelessWidget {
  const _Disponibilita({required this.disponibile});

  final bool disponibile;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final colore = disponibile ? const Color(0xFF2E7D32) : cs.error;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          disponibile
              ? Icons.check_circle_rounded
              : Icons.remove_circle_outline_rounded,
          size: 16,
          color: colore,
        ),
        const SizedBox(width: 6),
        Text(
          disponibile ? 'Disponibile' : 'Non disponibile',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: colore,
          ),
        ),
      ],
    );
  }
}
