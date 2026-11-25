import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/local/sqlite_store.dart';

void main() {
  sqfliteFfiInit();

  // Ogni store usa un file temporaneo distinto: il database in memoria di
  // sqflite_common_ffi è condiviso per percorso, e i test si contaminerebbero.
  final tempDir = Directory.systemTemp.createTempSync('informatore_test_');
  var counter = 0;

  SqliteStore nuovoStore() {
    counter++;
    return SqliteStore(
      factory: databaseFactoryFfi,
      path: '${tempDir.path}/test_$counter.db',
    );
  }

  tearDownAll(() {
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  group('cache', () {
    test('put/get snapshot', () async {
      final store = nuovoStore();
      await store.putSnapshot('medici', [
        {'id': 'm1', 'nome': 'Uno'},
        {'id': 'm2', 'nome': 'Due'},
      ]);
      final cached =
          await store.getSnapshot('medici', maxAge: const Duration(days: 1));
      expect(cached, isNotNull);
      expect(cached!.rows.length, 2);
    });

    test('snapshot scaduto restituisce null e viene cancellato', () async {
      final store = nuovoStore();
      await store.putSnapshot('medici', [
        {'id': 'm1'},
      ]);
      final cached = await store.getSnapshot('medici', maxAge: Duration.zero);
      expect(cached, isNull);
      // Una seconda lettura non deve trovare nulla: la scadenza cancella.
      final cached2 =
          await store.getSnapshot('medici', maxAge: const Duration(days: 1));
      expect(cached2, isNull);
    });

    test('row_count incoerente viene scartato', () async {
      final store = nuovoStore();
      await store.putSnapshot('bad', [
        {'id': 'm1'},
      ]);
      final db = await databaseFactoryFfi.openDatabase(
        '${tempDir.path}/test_$counter.db',
      );
      await db.update('cache', {'row_count': 99},
          where: 'table_name = ?', whereArgs: ['bad']);
      // Non chiudiamo: sqflite condivide la stessa connessione per percorso,
      // e chiuderla invalidierebbe anche quella dello store.

      final cached =
          await store.getSnapshot('bad', maxAge: const Duration(days: 1));
      expect(cached, isNull);
    });
  });

  group('coda', () {
    test('enqueue preserva l\'ordine seq', () async {
      final store = nuovoStore();
      await store.enqueue(Mutation.delete('medici', 'id', 'm2'));
      await store.enqueue(Mutation.delete('medici', 'id', 'm1'));
      final pending = await store.pendingMutations();
      expect(pending.map((m) => m.rigaPk), ['m2', 'm1']);
    });

    test('markFailed non rimuove; requeueFailed la rimette in coda', () async {
      final store = nuovoStore();
      final m = Mutation.delete('medici', 'id', 'm1');
      await store.enqueue(m);

      await store.markFailed(m.id, 'rifiutata');
      expect(await store.failedMutations(), hasLength(1));
      expect(await store.pendingMutations(), isEmpty);

      await store.requeueFailed(m.id);
      expect(await store.failedMutations(), isEmpty);
      expect(await store.pendingMutations(), hasLength(1));
    });

    test('removeMutation elimina e mutationById la ritrova prima', () async {
      final store = nuovoStore();
      final m = Mutation.delete('medici', 'id', 'm1');
      await store.enqueue(m);
      final letto = await store.mutationById(m.id);
      expect(letto?.rigaPk, 'm1');
      await store.removeMutation(m.id);
      expect(await store.mutationById(m.id), isNull);
    });

    test('clearMutations svuota la coda', () async {
      final store = nuovoStore();
      await store.enqueue(Mutation.delete('medici', 'id', 'm1'));
      await store.enqueue(Mutation.delete('medici', 'id', 'm2'));
      await store.clearMutations();
      expect(await store.pendingCount(), 0);
    });
  });
}