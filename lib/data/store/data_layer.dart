import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/store/connection_status.dart';
import 'package:informatoreMS20/data/store/table_store.dart';
import 'package:informatoreMS20/data/sync/mutation_sync_service.dart';
import 'package:informatoreMS20/data/sync/realtime_sync.dart';

/// Nome della tabella e colonna chiave primaria.
class TableSpec {
  const TableSpec(this.name, this.pk);
  final String name;
  final String pk;
}

/// Le tabelle che l'app legge e scrive.
///
/// `appuntamenti` e `storico_appuntamenti` non sono qui: l'app non li usa
/// (vedi §8.6 del piano) e le tabelle vengono rimosse.
const List<TableSpec> tableSpecs = [
  TableSpec('asl', 'codice'),
  TableSpec('distretti', 'codice'),
  TableSpec('zone', 'id'),
  TableSpec('specializzazioni', 'id'),
  TableSpec('aree', 'id'),
  TableSpec('medici', 'id'),
  TableSpec('fasceOrarie', 'id'),
  TableSpec('calendario_appuntamenti', 'id'),
  TableSpec('periodi_non_lavorativi', 'id'),
  // NB: il catalogo prodotti (`categorie`, `prodotti`, `varianti`) NON sta
  // qui di proposito. La schermata Prodotti usa store dedicati e la lettura
  // parte solo quando si apre quella voce: il sync manuale, il realtime e
  // l'invalidazione generale dei provider non devono toccare il catalogo.
];

/// Possiede tutto il layer dati: uno store per tabella, il servizio di flush
/// (unico, condiviso: la coda è globale e FIFO) e il realtime.
class DataLayer {
  DataLayer({
    required this.local,
    required this.connection,
    required this.onTablesChanged,
  }) {
    sync = MutationSyncService(
      local: local,
      stores: stores,
      connection: connection,
      onTablesChanged: onTablesChanged,
    );
    for (final spec in tableSpecs) {
      stores[spec.name] = TableStore(
        table: spec.name,
        pk: spec.pk,
        local: local,
        connection: connection,
        sync: sync,
      );
    }
    realtime = RealtimeSync(
      tables: [for (final spec in tableSpecs) spec.name],
      stores: stores,
      onTablesChanged: onTablesChanged,
    );
  }

  final LocalStore local;
  final ConnectionStatus connection;

  /// Notificata con le tabelle toccate dopo un flush riuscito o un evento
  /// realtime. Iniettabile: i test possono pilotarla senza una connessione.
  final void Function(Set<String> tabelle) onTablesChanged;

  /// Mappa `nome tabella -> TableStore`, condivisa con `MutationSyncService`.
  final Map<String, TableStore> stores = {};

  late final MutationSyncService sync;
  late final RealtimeSync realtime;

  /// Avvia gli aggiornamenti in tempo reale (serve Supabase inizializzato).
  void startRealtime() => realtime.start();

  Future<void> stopRealtime() => realtime.stop();

  void dispose() {
    sync.dispose();
    realtime.stop();
  }
}