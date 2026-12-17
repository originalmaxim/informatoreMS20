import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:informatoreMS20/core/models/categoria_prodotto.dart';
import 'package:informatoreMS20/data/repositories/catalogo_repository.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_catalogo_repository.dart';
import 'package:informatoreMS20/data/store/table_store.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';
import 'package:informatoreMS20/presentation/providers/utente_provider.dart';

/// Utente a cui era riservata la scheda Prodotti.
const String utenteProdotti = 'maxim';

/// true se la scheda Prodotti deve restare riservata a [utenteProdotti].
///
/// **Temporaneamente false**: per adesso il catalogo è aperto a tutti gli
/// utenti. Per riattivare il filtro basta riportare questa costante a `true`:
/// [prodottiAttiviProvider] torna a confrontare l'utente del login, senza
/// toccare schermate, test o altro codice.
const bool _prodottiSoloPerMaxim = false;

/// true quando la scheda Prodotti va mostrata.
///
/// È un filtro di **interfaccia**, non un'autenticazione: l'utente del login è
/// un'etichetta libera (chiave delle preferenze), non un'identità Supabase.
/// Con [_prodottiSoloPerMaxim] spento (com'è adesso) la scheda è attiva per
/// chiunque; riacceso, vale solo per [utenteProdotti] e per tutti gli altri la
/// schermata mostra soltanto "Non attiva per questo utente" e non legge il
/// catalogo. Confronto senza spazi ai bordi e indifferente a maiuscole/minuscole.
final prodottiAttiviProvider = Provider<bool>((ref) {
  if (!_prodottiSoloPerMaxim) return true;
  final utente = ref.watch(utenteCorrenteProvider);
  return utente.trim().toLowerCase() == utenteProdotti;
});

/// Store del catalogo, costruiti **fuori** dal layer dati generale.
///
/// Non stanno in `tableSpecs`: realtime, sync manuale e `invalidateTables`
/// non li conoscono, quindi il catalogo non viene letto quando si aggiornano
/// o invalidano gli altri provider. Questi store nascono solo quando la
/// schermata Prodotti chiede il catalogo e vengono rilasciati quando la si
/// lascia (`autoDispose`). Usano lo stesso `LocalStore`/`ConnectionStatus`
/// del resto dell'app, così cache e classificazione degli errori sono le
/// stesse; il catalogo però è di sola lettura (nessuna coda).
final _catalogoStoreProvider =
    Provider.autoDispose.family<TableStore, String>((ref, table) {
  final layer = ref.watch(dataLayerProvider);
  return TableStore(
    table: table,
    pk: 'id',
    local: layer.local,
    connection: layer.connection,
    sync: layer.sync,
  );
});

/// Repository del catalogo prodotti (sola lettura).
final catalogoRepositoryProvider =
    Provider.autoDispose<CatalogoRepository>((ref) {
  return SupabaseCatalogoRepository(
    categorie: ref.watch(_catalogoStoreProvider('categorie')),
    prodotti: ref.watch(_catalogoStoreProvider('prodotti')),
    varianti: ref.watch(_catalogoStoreProvider('varianti')),
  );
});

/// Catalogo raggruppato per categoria, per la schermata Prodotti.
///
/// **Non** osserva `datiVersionProvider`: la lettura deve partire solo
/// all'apertura della schermata, non a ogni giro di sincronizzazione o
/// invalidazione generale. Con `autoDispose`, uscendo da Prodotti il dato
/// (e gli store che lo hanno letto) vengono rilasciati; si rileggono alla
/// prossima apertura o con l'apposito pulsante "Ricarica".
final catalogoProvider =
    FutureProvider.autoDispose<List<CategoriaProdotto>>((ref) async {
  final repo = ref.watch(catalogoRepositoryProvider);
  return repo.getCatalogo();
});

/// Id dei prodotti spuntati nella schermata Prodotti.
///
/// La spunta serve alla futura email degli articoli selezionati: per ora la
/// scelta vive solo in memoria (non c'è ancora un ordine da salvare). Non è
/// `autoDispose`: uscendo e rientrando in Prodotti le spunte restano.
final selezioneProdottiProvider = StateProvider<Set<int>>(
  (ref) => const <int>{},
);
