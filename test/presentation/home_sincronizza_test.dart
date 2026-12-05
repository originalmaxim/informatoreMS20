import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/providers/local_store_provider.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/data/store/connection_status.dart';
import 'package:informatoreMS20/data/store/data_layer.dart';
import 'package:informatoreMS20/data/store/table_store.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';
import 'package:informatoreMS20/presentation/screens/home_screen.dart';

/// Regressione: il pulsante "Sincronizza" della Home.
///
/// È la via d'uscita quando le modifiche fatte da un altro dispositivo non
/// sono arrivate (il realtime di Supabase non recupera gli eventi persi in
/// background). Il provider fa il flush della coda e poi un refetch verificato
/// di TUTTE le tabelle. Qui si verifica che dica la verità su tre situazioni:
/// lettura riuscita, offline con cache, errore non di rete.
void main() {
  testWidgets('Sincronizza legge tutte le tabelle e dice "Sincronizzato"',
      (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final layer = _layerConStoreFinti();
    await tester.pumpWidget(_app(layer));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Sincronizza'));
    await tester.pumpAndSettle();

    // Il flush fa una lettura sulle tabelle toccate (qui nessuna, coda
    // vuota): ogni tabella è letta esattamente una volta dal pulsante.
    for (final store in layer.stores.values) {
      expect((store as _StoreFinto).letture, 1,
          reason: 'ogni tabella va riletta una volta');
    }
    expect(find.text('Sincronizzato'), findsOneWidget);
  });

  testWidgets('Sincronizza offline dice che i dati sono dalla cache',
      (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final layer = _layerConStoreFinti(offline: true);
    await tester.pumpWidget(_app(layer));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Sincronizza'));
    await tester.pumpAndSettle();

    // La lettura "riesce" (cache), ma il pulsante non deve mentire.
    expect(find.text('Sincronizzato'), findsNothing);
    expect(
      find.text('Nessuna connessione: stai vedendo gli ultimi dati disponibili.'),
      findsOneWidget,
    );
  });

  testWidgets('Sincronizza mostra l\'errore non di rete', (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final layer = _layerConStoreFinti(permessoNegato: true);
    await tester.pumpWidget(_app(layer));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Sincronizza'));
    await tester.pumpAndSettle();

    expect(
      find.text('Sincronizzazione non riuscita: controlla la connessione o riprova.'),
      findsOneWidget,
    );
  });
}

Widget _app(DataLayer layer) {
  return ProviderScope(
    overrides: [
      localStoreProvider.overrideWithValue(_StoreLocaleFinto()),
      dataLayerProvider.overrideWithValue(layer),
      // Il layer porta la SUA ConnectionStatus: il provider deve leggere la
      // stessa istanza, altrimenti il test osserva uno stato che nessuno
      // aggiorna.
      connectionStatusProvider.overrideWithValue(layer.connection),
    ],
    child: const MaterialApp(
      // Cornice minima: la Dashboard legge molti provider non previsti nei
      // test e le letture vere userebbero Supabase (non inizializzato).
      home: Scaffold(body: SincronizzaButton()),
    ),
  );
}

/// Layer con store finti al posto delle tabelle reali (nei test Supabase non
/// è inizializzato e non esiste un server da cui leggere).
DataLayer _layerConStoreFinti({
  bool offline = false,
  bool permessoNegato = false,
}) {
  final connection = ConnectionStatus();
  final layer = DataLayer(
    local: _StoreLocaleFinto(),
    connection: connection,
    onTablesChanged: (_) {},
  );
  for (final spec in tableSpecs) {
    layer.stores[spec.name] = _StoreFinto(
      table: spec.name,
      pk: spec.pk,
      local: layer.local,
      connection: connection,
      sync: layer.sync,
      offline: offline,
      permessoNegato: permessoNegato,
    );
  }
  return layer;
}

class _StoreFinto extends TableStore {
  _StoreFinto({
    required super.table,
    required super.pk,
    required super.local,
    required super.connection,
    required super.sync,
    required this.offline,
    required this.permessoNegato,
  });

  final bool offline;
  final bool permessoNegato;

  /// Letture invocate dal pulsante.
  int letture = 0;

  @override
  Future<List<Map<String, dynamic>>> getAllRows() async {
    letture++;
    if (permessoNegato) {
      throw RejectedWriteException('permesso negato', 403, '');
    }
    if (offline) {
      // Stessa cosa che fa `TableStore.getAllRows` quando la cache c'è: la
      // rete fallisce ma la tabella resta disponibile "dalla cache".
      connection.setTableFromCache(table, true);
      return const [];
    }
    connection.setTableFromCache(table, false);
    return const [];
  }
}

/// [LocalStore] vuoto: coda sempre vuota, cache sempre assente.
class _StoreLocaleFinto implements LocalStore {
  @override
  Future<void> putSnapshot(String table, List<Map<String, dynamic>> rows) async {}

  @override
  Future<CachedRows?> getSnapshot(
    String table, {
    required Duration maxAge,
  }) async =>
      null;

  @override
  Future<void> clearSnapshot(String table) async {}

  @override
  Future<void> enqueue(Mutation m) async {}

  @override
  Future<List<Mutation>> pendingMutations() async => const [];

  @override
  Future<List<Mutation>> failedMutations() async => const [];

  @override
  Future<int> pendingCount() async => 0;

  @override
  Future<int> failedCount() async => 0;

  @override
  Future<Mutation?> mutationById(String id) async => null;

  @override
  Future<void> removeMutation(String id) async {}

  @override
  Future<void> markFailed(String id, String errore) async {}

  @override
  Future<void> incrementAttempts(String id) async {}

  @override
  Future<void> requeueFailed(String id) async {}

  @override
  Future<void> clearMutations() async {}
}
