import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_calendario_repository.dart';
import 'package:informatoreMS20/data/store/connection_status.dart';
import 'package:informatoreMS20/data/store/table_store.dart';
import 'package:informatoreMS20/data/sync/mutation_sync_service.dart';

/// Cancellazione di un appuntamento: **solo** una riga che esiste in tabella
/// deve produrre una mutazione.
///
/// I proposti sono generati dallo scheduler in memoria e non vengono mai
/// scritti: il loro id non esiste in tabella. Una `DELETE ... WHERE id = <uuid
/// effimero>` non cancellerebbe nulla e, marcata "failed", resterebbe appesa in
/// coda per sempre (le operazioni pendenti non si eliminano da sole). Quindi
/// per un id che non c'è non si accoda niente e si risponde "fatto".
void main() {
  final rigaInTabella = {
    'id': 'app-1',
    'medicoId': 'm1',
    'data': DateTime(2026, 12, 4, 9, 30).toIso8601String(),
    'stato': StatoCalendario.concordato.name,
  };

  /// Store con la scrittura registrata e la lettura stubbata: nessuna rete.
  _TableStoreFinto storeCon(List<Map<String, dynamic>> righe) =>
      _TableStoreFinto(
        righe: righe,
        coda: [],
        local: _LocalStoreFinto([]),
      );

  test('un id che esiste in tabella accoda la cancellazione', () async {
    final store = storeCon([rigaInTabella]);
    final repo = SupabaseCalendarioRepository(store);

    await repo.delete('app-1');

    expect(store.coda, hasLength(1), reason: 'la cancellazione va accodata');
    expect(store.coda.single.tipo, TipoMutazione.delete);
    expect(store.coda.single.rigaPk, 'app-1');
  });

  test('un id che NON esiste (proposto) non accoda nulla', () async {
    final store = storeCon([rigaInTabella]);
    final repo = SupabaseCalendarioRepository(store);

    // 'proposto-uuid' è l'id effimero di un appuntamento generato in memoria.
    final result = await repo.delete('proposto-uuid');

    expect(store.coda, isEmpty,
        reason: 'nessuna riga da cancellare: niente mutazione in coda');
    expect(result.synced, isTrue,
        reason: 'non c\'era nulla da fare, e non è un errore');
  });

  test('a tabella vuota non accoda nulla', () async {
    final store = storeCon([]);
    final repo = SupabaseCalendarioRepository(store);

    final result = await repo.delete('qualsiasi');

    expect(store.coda, isEmpty);
    expect(result.synced, isTrue);
  });
}

/// `TableStore` col minimo indispensabile: la vista arriva da [righe] e le
/// mutazioni finiscono in [coda], senza toccare Supabase.
class _TableStoreFinto extends TableStore {
  _TableStoreFinto({
    required this.righe,
    required this.coda,
    required LocalStore local,
  }) : super(
          table: 'calendario_appuntamenti',
          pk: 'id',
          local: local,
          connection: _ConnectionStatusFinto(),
          sync: _SyncFinto(),
        );

  final List<Map<String, dynamic>> righe;
  final List<Mutation> coda;

  @override
  Future<List<Map<String, dynamic>>> getAllRows() async => righe;

  @override
  Future<WriteResult> write(Mutation m) async {
    coda.add(m);
    // Il flush finto non svuota la coda: per il chiamante è "in coda".
    return WriteResult(mutationId: m.id, synced: false);
  }
}

class _ConnectionStatusFinto extends ConnectionStatus {}

class _SyncFinto implements MutationSyncService {
  @override
  dynamic noSuchMethod(Invocation invocation) async => null;
}

/// Store locale in memoria, usato solo per costruire il `TableStore`.
class _LocalStoreFinto implements LocalStore {
  _LocalStoreFinto(this.coda);
  final List<Mutation> coda;

  @override
  Future<void> enqueue(Mutation m) async => coda.add(m);

  @override
  Future<Mutation?> mutationById(String id) async =>
      coda.where((m) => m.id == id).firstOrNull;

  @override
  Future<List<Mutation>> pendingMutations() async =>
      coda.where((m) => m.stato == 'pending').toList();

  @override
  Future<List<Mutation>> failedMutations() async => const [];

  @override
  Future<int> pendingCount() async => coda.length;

  @override
  Future<int> failedCount() async => 0;

  @override
  Future<void> removeMutation(String id) async =>
      coda.removeWhere((m) => m.id == id);

  @override
  Future<void> markFailed(String id, String errore) async {}

  @override
  Future<void> incrementAttempts(String id) async {}

  @override
  Future<void> requeueFailed(String id) async {}

  @override
  Future<void> clearMutations() async => coda.clear();

  @override
  Future<void> putSnapshot(String table, List<Map<String, dynamic>> rows) async {}

  @override
  Future<CachedRows?> getSnapshot(String table, {required Duration maxAge}) async =>
      null;

  @override
  Future<void> clearSnapshot(String table) async {}
}
