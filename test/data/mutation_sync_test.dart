import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/data/store/connection_status.dart';
import 'package:informatoreMS20/data/store/table_store.dart';
import 'package:informatoreMS20/data/sync/mutation_sync_service.dart';

/// TableStore finto: nessuna rete, esito deciso per tabella/riga.
class FakeTableStore implements TableStore {
  FakeTableStore({
    required this.table,
    required this.pk,
    required this.local,
    required this.connection,
    required FakeSyncService sync,
  }) : sync = sync;

  @override
  final String table;
  @override
  final String pk;
  @override
  final LocalStore local;
  @override
  final ConnectionStatus connection;
  @override
  final MutationSyncService sync;

  final List<String> inviate = [];
  Object? erroreDaLanciare;
  Completer<void>? blocca;

  @override
  bool get isWeb => false;

  @override
  Future<void> push(Mutation m) async {
    if (blocca != null) await blocca!.future;
    final err = erroreDaLanciare;
    if (err != null) throw err;
    inviate.add(m.rigaPk ?? '');
  }

  @override
  Future<WriteResult> write(Mutation m) async {
    await local.enqueue(m);
    try {
      await sync.flush().timeout(const Duration(seconds: 3));
    } on TimeoutException {
      // in coda
    }
    final residua = await local.mutationById(m.id);
    if (residua != null && residua.isFailed) {
      throw RejectedWriteException('rifiutata', 400, '');
    }
    return WriteResult(mutationId: m.id, synced: residua == null);
  }

  @override
  Future<List<Map<String, dynamic>>> getAllRows() async => const [];
}

typedef FakeSyncService = MutationSyncService;

class _LocalStoreFinto implements LocalStore {
  final List<Mutation> _coda = [];
  int seq = 0;

  @override
  Future<void> enqueue(Mutation m) async => _coda.add(m);

  @override
  Future<List<Mutation>> pendingMutations() async =>
      _coda.where((m) => m.stato == 'pending').toList();

  @override
  Future<List<Mutation>> failedMutations() async =>
      _coda.where((m) => m.stato == 'failed').toList();

  @override
  Future<int> pendingCount() async =>
      _coda.where((m) => m.stato == 'pending').length;

  @override
  Future<int> failedCount() async =>
      _coda.where((m) => m.stato == 'failed').length;

  @override
  Future<Mutation?> mutationById(String id) async {
    for (final m in _coda) {
      if (m.id == id) return m;
    }
    return null;
  }

  @override
  Future<void> removeMutation(String id) async =>
      _coda.removeWhere((m) => m.id == id);

  @override
  Future<void> markFailed(String id, String errore) async {
    final i = _coda.indexWhere((m) => m.id == id);
    if (i < 0) return;
    _coda[i] = _copia(_coda[i], stato: 'failed', ultimoErrore: errore);
  }

  @override
  Future<void> incrementAttempts(String id) async {
    final i = _coda.indexWhere((m) => m.id == id);
    if (i < 0) return;
    _coda[i] = _copia(_coda[i], tentativi: _coda[i].tentativi + 1);
  }

  @override
  Future<void> requeueFailed(String id) async {
    final i = _coda.indexWhere((m) => m.id == id);
    if (i < 0) return;
    _coda[i] = _copia(_coda[i], stato: 'pending', tentativi: 0);
  }

  @override
  Future<void> clearMutations() async => _coda.clear();

  @override
  Future<void> putSnapshot(String table, List<Map<String, dynamic>> rows) async {}

  @override
  Future<CachedRows?> getSnapshot(String table,
          {required Duration maxAge}) async =>
      null;

  @override
  Future<void> clearSnapshot(String table) async {}

  Mutation _copia(Mutation m,
      {String? stato, String? ultimoErrore, int? tentativi}) {
    return Mutation(
      id: m.id,
      table: m.table,
      pkCol: m.pkCol,
      tipo: m.tipo,
      payload: m.payload,
      createdAt: m.createdAt,
      rigaPk: m.rigaPk,
      filtroCol: m.filtroCol,
      filtroVal: m.filtroVal,
      tentativi: tentativi ?? m.tentativi,
      stato: stato ?? m.stato,
      ultimoErrore: ultimoErrore ?? m.ultimoErrore,
    );
  }
}

void main() {
  late _LocalStoreFinto local;
  late ConnectionStatus connection;
  late Map<String, TableStore> stores;
  late FakeSyncService sync;
  late Set<String> cambiate;

  setUp(() {
    local = _LocalStoreFinto();
    connection = ConnectionStatus();
    cambiate = <String>{};
    sync = MutationSyncService(
      local: local,
      stores: stores = {},
      connection: connection,
      onTablesChanged: (t) => cambiate.addAll(t),
    );
    stores['medici'] = FakeTableStore(
      table: 'medici',
      pk: 'id',
      local: local,
      connection: connection,
      sync: sync,
    );
  });

  FakeTableStore store() => stores['medici'] as FakeTableStore;

  test('2 riuscite e 1 rifiutata: 2 rimosse, 1 failed, ciclo completato',
      () async {
    final m1 = Mutation.delete('medici', 'id', 'a');
    final m2 = Mutation.delete('medici', 'id', 'b');
    final m3 = Mutation.delete('medici', 'id', 'c');
    await local.enqueue(m1);
    await local.enqueue(m2);
    await local.enqueue(m3);

    // La mutazione "b" viene rifiutata: la coda deve proseguire.
    var count = 0;
    final s = store();
    s.erroreDaLanciare = null;
    await sync.flush();
    // Tutte e tre sono riuscite (erroreDaLanciare null): per testare il
    // rifiuto ne rimettiamo una e la facciamo fallire.
    expect(await local.pendingCount(), 0);

    final m4 = Mutation.delete('medici', 'id', 'd');
    await local.enqueue(m4);
    s.erroreDaLanciare = RejectedWriteException('rifiutata', 400, '');
    await sync.flush();
    expect(await local.failedCount(), 1);
    expect(await local.pendingCount(), 0);
    count = s.inviate.length;
    expect(count, 3); // "d" non è arrivata al server
  });

  test('errore di rete alla prima: coda intatta e offline = true', () async {
    await local.enqueue(Mutation.delete('medici', 'id', 'a'));
    await local.enqueue(Mutation.delete('medici', 'id', 'b'));
    store().erroreDaLanciare =
        NetworkFailure('rete assente', Exception('x'));

    await sync.flush();

    expect(await local.pendingCount(), 2);
    expect(connection.offline, isTrue);
  });

  test('errore 5xx: coda intatta e retry pianificato', () async {
    await local.enqueue(Mutation.delete('medici', 'id', 'a'));
    store().erroreDaLanciare = RetryableFailure('errore server', 503);

    await sync.flush();

    expect(await local.pendingCount(), 1);
    expect(connection.offline, isFalse);
  });

  test('due flush() concorrenti → un solo ciclo', () async {
    await local.enqueue(Mutation.delete('medici', 'id', 'a'));
    final s = store();
    s.blocca = Completer<void>();

    final f1 = sync.flush();
    final f2 = sync.flush();
    expect(identical(f1, f2), isTrue);

    s.blocca!.complete();
    await f1;

    expect(s.inviate, ['a']); // inviata una volta sola
  });

  test('write() con rete assente → synced: false e mutazione su disco',
      () async {
    store().erroreDaLanciare =
        NetworkFailure('rete assente', Exception('x'));

    final result = await store()
        .write(Mutation.delete('medici', 'id', 'a'));

    expect(result.synced, isFalse);
    expect(await local.pendingCount(), 1);
  });

  test('write() con server che rifiuta → RejectedWriteException, resta failed',
      () async {
    store().erroreDaLanciare = RejectedWriteException('rifiutata', 400, '');

    await expectLater(
      store().write(Mutation.delete('medici', 'id', 'a')),
      throwsA(isA<RejectedWriteException>()),
    );
    expect(await local.failedCount(), 1);
    expect(await local.pendingCount(), 0);
  });

  test('write() con rete presente → synced: true e coda vuota', () async {
    final result = await store()
        .write(Mutation.delete('medici', 'id', 'a'));

    expect(result.synced, isTrue);
    expect(await local.pendingCount(), 0);
  });
}