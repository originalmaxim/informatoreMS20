import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:postgrest/postgrest.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/data/remote/paged_fetch.dart';
import 'package:informatoreMS20/data/store/connection_status.dart';
import 'package:informatoreMS20/data/store/row_view.dart';
import 'package:informatoreMS20/data/sync/mutation_sync_service.dart';

/// Una istanza per tabella. I repository non conoscono né cache né coda:
/// chiamano solo questo.
class TableStore {
  TableStore({
    required this.table,
    required this.pk,
    required this.local,
    required this.connection,
    required this.sync,
  });

  final String table;
  final String pk;
  final LocalStore local;
  final ConnectionStatus connection;

  /// Il servizio di flush. Creato una volta sola e condiviso da tutte le
  /// tabelle: la coda è unica e l'ordine FIFO è globale. `TableStore` non
  /// crea mai un flush per conto suo.
  final MutationSyncService sync;

  static const Duration _cacheMaxAge = Duration(days: 7);
  static const Duration _timeout = Duration(seconds: 15);

  /// Quanto si aspetta, al massimo, che il flush immediato confermi la
  /// scrittura. Oltre, la UI mostra "in attesa" e il sync prosegue.
  static const Duration _writeWait = Duration(seconds: 3);

  SupabaseClient get _db => Supabase.instance.client;

  bool get isWeb => kIsWeb;

  // ------------------------------------------------------------------ lettura

  /// Vista completa: dal server se possibile, dalla cache se la rete manca,
  /// in entrambi i casi con la coda applicata sopra.
  ///
  /// Solleva:
  /// - [PartialDataException] se il server non restituisce tutte le righe;
  /// - [RejectedWriteException] / [DataException] per errori non di rete;
  /// - [NetworkFailure] se la rete manca e non c'è cache (o è scaduta).
  Future<List<Map<String, dynamic>>> getAllRows() async {
    var base = <Map<String, dynamic>>[];

    try {
      base = await _fetchAllVerified();
      await local.putSnapshot(table, base);
      connection.setTableFromCache(table, false);
    } on NetworkFailure {
      final cached = await local.getSnapshot(table, maxAge: _cacheMaxAge);
      if (cached == null) rethrow;
      base = cached.rows;
      connection.setTableFromCache(table, true);
    }

    final mutazioni = isWeb ? <Mutation>[] : await local.pendingMutations();
    if (mutazioni.isEmpty) return base;

    final vista = applyMutations(
      table: table,
      pkCol: pk,
      snapshot: base,
      mutazioni: mutazioni,
    );
    return _sortByPk(vista);
  }

  Future<List<Map<String, dynamic>>> _fetchAllVerified() {
    return fetchAllPaged(
      table: table,
      pk: pk,
      fetchPage: _fetchPage,
    );
  }

  Future<PageResult> _fetchPage({
    required int from,
    required int to,
    required bool withCount,
  }) {
    return _guard(() async {
      // Vedi §5.4 del piano: select() non accetta count; order/range vanno
      // PRIMA di .count(), che cambia il tipo di ritorno.
      // .retry() è disponibile sul builder iniziale: il retry della libreria
      // resta disattivato perché il retry lo governiamo noi.
      final base = _db.from(table).select('*').retry(enabled: false);
      if (withCount) {
        final response = await base
            .order(pk, ascending: true)
            .range(from, to)
            .count(CountOption.exact);
        return PageResult(
          rows: response.data.map((r) => Map<String, dynamic>.from(r)).toList(),
          total: response.count,
        );
      }
      final rows = await base.order(pk, ascending: true).range(from, to);
      return PageResult(
        rows: rows.map((r) => Map<String, dynamic>.from(r)).toList(),
        total: null,
      );
    });
  }

  /// Traduce in [NetworkFailure] SOLO gli errori di rete.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(_timeout);
    } on NetworkFailure {
      rethrow;
    } catch (e) {
      // classifyError traduce TimeoutException in NetworkFailure, così la coda
      // aspetta invece di marcare "failed".
      throw classifyError(e);
    }
  }

  // ---------------------------------------------------------------- scrittura

  /// Scrive. Su mobile/desktop: accoda SEMPRE prima, poi tenta l'invio.
  /// La vista locale è già aggiornata in entrambi i casi, perché
  /// [getAllRows] applica la coda sopra l'istantanea.
  ///
  /// Non solleva per mancanza di rete: la mutazione resta in coda.
  /// Solleva [RejectedWriteException] solo se il server rifiuta, e in quel caso
  /// la mutazione è già stata marcata `failed` (non persa).
  ///
  /// Su web non esiste coda: o riesce subito, o solleva [OfflineWriteException].
  Future<WriteResult> write(Mutation m) async {
    if (isWeb) {
      try {
        await _writeNow(m); // nessuna coda: o riesce subito, o fallisce
      } on NetworkFailure catch (e) {
        // Su web non esiste una coda in cui conservare la scrittura: deve
        // fallire subito con un messaggio esplicito.
        throw OfflineWriteException(
          'Connessione richiesta per salvare: ${e.message}',
        );
      }
      return WriteResult(mutationId: m.id, synced: true);
    }

    // 1) Sempre prima sul disco. Da questo momento la modifica non è persa,
    //    anche se l'app viene chiusa immediatamente dopo.
    await local.enqueue(m);

    // 2) Tentativo immediato, rispettando l'ordine FIFO della coda: si chiama
    //    flush(), non un invio diretto della sola mutazione, altrimenti si
    //    salterebbe la coda delle operazioni precedenti sulla stessa tabella.
    //    Si aspetta al massimo _writeWait: l'utente non deve restare bloccato
    //    se la rete è lenta o assente.
    try {
      await sync.flush().timeout(_writeWait);
    } on TimeoutException {
      // flush ancora in corso in background: per il chiamante è "in coda".
    }

    // 3) Stato reale della mutazione, letto dal database (unico a saperlo).
    final residua = await local.mutationById(m.id);

    if (residua != null && residua.isFailed) {
      throw RejectedWriteException(
        'Operazione rifiutata dal server: '
        '${residua.ultimoErrore ?? 'errore sconosciuto'}',
        0,
        residua.ultimoErrore ?? '',
      );
    }

    connection.setQueueCounts(
      await local.pendingCount(),
      await local.failedCount(),
    );

    // residua == null  -> rimossa dopo l'invio riuscito
    return WriteResult(mutationId: m.id, synced: residua == null);
  }

  Future<void> _writeNow(Mutation m) async {
    await _guard(() => _send(m));
  }

  /// Invia una singola mutazione al server. Usato dal sync.
  Future<void> push(Mutation m) async {
    await _guard(() => _send(m));
  }

  Future<void> _send(Mutation m) async {
    switch (m.tipo) {
      case TipoMutazione.upsert:
        await _db.from(table).upsert(m.payload, onConflict: pk);
      case TipoMutazione.update:
        await _db.from(table).update(m.payload).eq(pk, m.rigaPk!);
      case TipoMutazione.delete:
        await _db.from(table).delete().eq(pk, m.rigaPk!);
      case TipoMutazione.deleteWhere:
        await _db.from(table).delete().eq(m.filtroCol!, m.filtroVal!);
    }
  }

  List<Map<String, dynamic>> _sortByPk(List<Map<String, dynamic>> rows) {
    rows.sort((a, b) => a[pk].toString().compareTo(b[pk].toString()));
    return rows;
  }
}