import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:informatoreMS20/core/models/categoria_prodotto.dart';
import 'package:informatoreMS20/core/models/prodotto.dart';
import 'package:informatoreMS20/presentation/providers/prodotti_provider.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';
import 'package:informatoreMS20/presentation/widgets/invio_email_prodotti_dialog.dart';
import 'package:informatoreMS20/presentation/widgets/prodotto_dettaglio_dialog.dart';
import 'package:informatoreMS20/presentation/widgets/prodotto_foto.dart';
import 'package:informatoreMS20/presentation/widgets/prodotto_prezzo.dart';

/// Catalogo prodotti, diviso per categoria.
///
/// Ogni articolo mostra foto, nome, prezzo (con il listino barrato se diverso),
/// le varianti disponibili e una casella di spunta. Toccando la riga si apre
/// la scheda completa con foto grande e descrizione. Il pulsante in alto a
/// destra è l'imbocco della futura email con gli articoli selezionati: per ora
/// dice soltanto che la funzione non è configurata.
class ProdottiScreen extends ConsumerWidget {
  const ProdottiScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Il controllo viene PRIMA di ogni provider del catalogo: quando il filtro
    // per utente è acceso (`_prodottiSoloPerMaxim`), gli altri non leggono
    // nessuna tabella (né scaricano foto). Non è una protezione dei dati (le
    // policy RLS restano quelle di sempre), è la regola di scheda chiesta per
    // l'interfaccia. Per adesso il filtro è spento e la scheda è aperta a tutti.
    if (!ref.watch(prodottiAttiviProvider)) return _nonAttiva(context);

    final catalogoAsync = ref.watch(catalogoProvider);
    final selezionati = ref.watch(selezioneProdottiProvider);

    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('Prodotti'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Ricarica',
            onPressed: () => ref.invalidate(catalogoProvider),
          ),
          IconButton(
            icon: const Icon(Icons.mail_outline_rounded),
            tooltip: 'Invia gli articoli selezionati',
            onPressed: () => _mostraInvioEmail(context, selezionati.length),
          ),
        ],
      ),
      body: catalogoAsync.when(
        data: (categorie) {
          if (categorie.isEmpty) return _vuoto(context);
          return _elenco(context, ref, categorie, selezionati);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => _errore(context, ref, err),
      ),
    );
  }

  /// Schermata per gli utenti diversi da `maxim` quando il filtro per utente è
  /// acceso: solo l'avviso, nessuna lettura del catalogo e nessuna azione.
  Widget _nonAttiva(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('Prodotti'),
        centerTitle: true,
      ),
      body: Center(
        child: Text(
          'Non attiva per questo utente.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _elenco(
    BuildContext context,
    WidgetRef ref,
    List<CategoriaProdotto> categorie,
    Set<int> selezionati,
  ) {
    final righe = <Widget>[];

    if (selezionati.isNotEmpty) {
      righe.add(_bannerSelezione(context, ref, selezionati.length));
    }

    for (final categoria in categorie) {
      righe.add(_intestazioneCategoria(context, categoria));
      for (final prodotto in categoria.prodotti) {
        righe.add(
          _rigaProdotto(
            context,
            ref,
            prodotto,
            categoria.descrizione,
            selezionato: selezionati.contains(prodotto.id),
          ),
        );
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: righe,
    );
  }

  Widget _bannerSelezione(BuildContext context, WidgetRef ref, int quanti) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: cs.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.check_box_rounded, size: 18, color: cs.onPrimaryContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              quanti == 1
                  ? '1 articolo selezionato'
                  : '$quanti articoli selezionati',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: cs.onPrimaryContainer,
              ),
            ),
          ),
          TextButton(
            onPressed: () =>
                ref.read(selezioneProdottiProvider.notifier).state =
                    const <int>{},
            child: const Text('Deseleziona'),
          ),
        ],
      ),
    );
  }

  Widget _intestazioneCategoria(
    BuildContext context,
    CategoriaProdotto categoria,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(
              color: cs.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              categoria.descrizione,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
          ),
          Text(
            '${categoria.prodotti.length}',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _rigaProdotto(
    BuildContext context,
    WidgetRef ref,
    Prodotto prodotto,
    String categoria, {
    required bool selezionato,
  }) {
    final cs = Theme.of(context).colorScheme;
    final varianti = prodotto.variantiPerAttributo;
    final attivo = prodotto.disponibile;

    return Opacity(
      opacity: attivo ? 1 : 0.55,
      child: Card(
        clipBehavior: Clip.antiAlias,
        margin: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          onTap: () => mostraProdottoDettaglio(
            context,
            prodotto,
            categoria: categoria,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 2, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Foto dell'`urlfoto`, non troppo grande: la riga resta
                // leggera e il nome sta affianco, non sotto.
                ProdottoFoto(url: prodotto.urlfoto, height: 84, width: 84),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        prodotto.nome,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 5),
                      PrezzoProdotto(prodotto: prodotto),
                      if (!attivo) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Non disponibile',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: cs.error,
                          ),
                        ),
                      ],
                      // Varianti possibili, una riga per attributo:
                      // "Formato: 200 ml" / "Formula: A · B".
                      for (final voce in varianti.entries) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${voce.key}: ${voce.value.join(' · ')}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: cs.onSurfaceVariant,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Checkbox(
                  value: selezionato,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: attivo ? (_) => _inverti(ref, prodotto.id) : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _inverti(WidgetRef ref, int id) {
    final corrente = ref.read(selezioneProdottiProvider);
    final nuovo = Set<int>.of(corrente);
    if (!nuovo.remove(id)) nuovo.add(id);
    ref.read(selezioneProdottiProvider.notifier).state = nuovo;
  }

  Future<void> _mostraInvioEmail(
    BuildContext context,
    int selezionati,
  ) async {
    // Il dialogo chiede medico (facoltativo, con la sua email proposta) e
    // email del destinatario. Per ora non si spedisce niente: si conferma
    // soltanto che la posta non è ancora configurata.
    final email = await mostraInvioEmailProdotti(
      context,
      quantita: selezionati,
    );
    if (email == null || !context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Manca configurazione posta.')),
      );
  }

  Widget _vuoto(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.inventory_2_outlined,
              size: 64,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 12),
            Text(
              'Nessun prodotto nel catalogo',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 4),
            Text(
              'Il catalogo va importato con scripts/supabase/import_catalogo.py.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errore(BuildContext context, WidgetRef ref, Object err) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Errore: $err', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => ref.invalidate(catalogoProvider),
              child: const Text('Riprova'),
            ),
          ],
        ),
      ),
    );
  }
}
