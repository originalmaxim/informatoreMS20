import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/providers/local_store_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';

/// Regressione: l'invalidazione dopo un flush non deve passare dal `Ref` di
/// `dataLayerProvider`.
///
/// `dataLayerProvider` è a monte di ogni provider dati: i repository sono
/// costruiti su `tableStoreProvider`, che lo osserva. Invalidare dal suo `Ref`
/// faceva scattare `CircularDependencyError` in debug, e il flush della coda
/// moriva a metà: la scrittura restava salvata ma la UI non si riallineava.
/// Il percorso passa ora dal `ProviderContainer`.
///
/// Il primo test guida il wiring reale (`dataLayerProvider.onTablesChanged`),
/// quindi fallisce anche se qualcuno rimette `ref.invalidate` nel provider.
void main() {
  ProviderContainer nuovoContainer() => ProviderContainer(
        // Nessuno store reale: qui interessa solo il grafo dei provider.
        overrides: [localStoreProvider.overrideWithValue(_StoreFinto())],
      );

  test('il wiring reale di dataLayer non solleva quando invalida', () {
    final container = nuovoContainer();
    addTearDown(container.dispose);

    // Ordine identico all'avvio dell'app: prima il layer dati...
    final layer = container.read(dataLayerProvider);

    // ...poi un provider dati che la UI osserva. Le letture fallirebbero
    // (nessun server nei test): basta che l'elemento esista nel grafo.
    container.listen(calendarioProvider, (_, _) {}, fireImmediately: true);

    // È esattamente ciò che `MutationSyncService` chiama dopo un flush.
    expect(
      () => layer.onTablesChanged({'calendario_appuntamenti'}),
      returnsNormally,
    );
    expect(container.read(datiVersionProvider), 1);
  });

  test('invalidateTables è richiamabile più volte e su tabella sconosciuta',
      () {
    final container = nuovoContainer();
    addTearDown(container.dispose);

    container.read(dataLayerProvider);

    expect(
      () => invalidateTables(container, {'tabella_inesistente'}),
      returnsNormally,
    );
    expect(
      () => invalidateTables(container, {'medici', 'fasceOrarie'}),
      returnsNormally,
    );
    // La rete di sicurezza scatta una volta per chiamata.
    expect(container.read(datiVersionProvider), 2);
  });
}

/// [LocalStore] vuoto: nessuna persistenza, coda sempre vuota.
class _StoreFinto implements LocalStore {
  @override
  Future<void> putSnapshot(String table, List<Map<String, dynamic>> rows) async {}

  @override
  Future<CachedRows?> getSnapshot(String table, {required Duration maxAge}) async =>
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
