import 'package:informatoreMS20/core/models/categoria_prodotto.dart';
import 'package:informatoreMS20/core/models/prodotto.dart';
import 'package:informatoreMS20/core/models/variante_prodotto.dart';
import 'package:informatoreMS20/data/repositories/catalogo_repository.dart';
import 'package:informatoreMS20/data/store/table_store.dart';

/// Repository Supabase del catalogo prodotti.
///
/// Tre tabelle lette con la stessa via di tutto il resto dell'app
/// (`TableStore.getAllRows`: lettura verificata, cache, coda): `categorie`,
/// `prodotti` e `varianti`. L'unione è qui, non nei modelli: `prodotti` non
/// contiene le varianti, che vivono nella tabella `varianti` per SKU.
class SupabaseCatalogoRepository implements CatalogoRepository {
  SupabaseCatalogoRepository({
    required TableStore categorie,
    required TableStore prodotti,
    required TableStore varianti,
  })  : _categorie = categorie,
        _prodotti = prodotti,
        _varianti = varianti;

  final TableStore _categorie;
  final TableStore _prodotti;
  final TableStore _varianti;

  /// Etichetta del gruppo per gli articoli senza una categoria valida.
  static const String senzaCategoria = 'Senza categoria';

  @override
  Future<List<CategoriaProdotto>> getCatalogo() async {
    final righeCategorie = await _categorie.getAllRows();
    final righeProdotti = await _prodotti.getAllRows();
    final righeVarianti = await _varianti.getAllRows();

    final variantiPerSku = <String, List<VarianteProdotto>>{};
    for (final riga in righeVarianti) {
      final variante = VarianteProdotto.fromJson(riga);
      final sku = (riga['sku'] as String?) ?? '';
      if (sku.isEmpty) continue;
      variantiPerSku.putIfAbsent(sku, () => <VarianteProdotto>[]).add(variante);
    }

    final nomiCategorie = <int, String>{};
    for (final riga in righeCategorie) {
      final id = _intero(riga['id']);
      nomiCategorie[id] = ((riga['descrizione'] as String?) ?? '').trim();
    }

    final prodotti = righeProdotti.map((riga) {
      final prodotto = Prodotto.fromJson(riga);
      return prodotto.copyWith(
        varianti: variantiPerSku[prodotto.sku] ?? const <VarianteProdotto>[],
      );
    }).toList()
      ..sort(
        (a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()),
      );

    // Un gruppo per ogni categoria del catalogo, nell'ordine della tabella
    // (= ordine del menu del sito). Le categorie rimaste vuote non si
    // mostrano: un'intestazione senza articoli sarebbe solo rumore.
    final gruppi = <int, List<Prodotto>>{};
    for (final prodotto in prodotti) {
      final chiave = prodotto.idcateg != null &&
              nomiCategorie.containsKey(prodotto.idcateg)
          ? prodotto.idcateg!
          : -1;
      gruppi.putIfAbsent(chiave, () => <Prodotto>[]).add(prodotto);
    }

    final risultato = <CategoriaProdotto>[];
    for (final id in nomiCategorie.keys) {
      final lista = gruppi[id];
      if (lista == null || lista.isEmpty) continue;
      risultato.add(
        CategoriaProdotto(
          id: id,
          descrizione: nomiCategorie[id]!,
          prodotti: lista,
        ),
      );
    }

    // Gli articoli senza categoria (o con una categoria non più in tabella)
    // finiscono in fondo, in un gruppo esplicito.
    final senza = gruppi[-1];
    if (senza != null && senza.isNotEmpty) {
      risultato.add(
        CategoriaProdotto(
          id: -1,
          descrizione: senzaCategoria,
          prodotti: senza,
        ),
      );
    }
    return risultato;
  }

  static int _intero(Object? valore) {
    if (valore is int) return valore;
    if (valore is num) return valore.toInt();
    return int.tryParse(valore?.toString() ?? '') ?? -1;
  }
}
