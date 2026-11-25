import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/data/store/connection_status.dart';
import 'package:informatoreMS20/data/store/table_store.dart';

/// Ciclo di invio della coda, FIFO assoluto.
///
/// Regole:
/// - si invia una mutazione alla volta, in ordine di `seq`;
/// - un errore di rete interrompe il ciclo (le successive non hanno speranza);
/// - un errore temporaneo (5xx/429) interrompe il ciclo e pianifica un retry;
/// - un errore definitivo (4xx, vincoli, RLS) marca la mutazione `failed` e
///   prosegue con la successiva: un'operazione sbagliata non blocca tutto;
/// - dopo un ciclo con almeno un invio riuscito, refetch verificato delle
///   tabelle toccate e invalidazione dei provider.
class MutationSyncService {
  MutationSyncService({
    required LocalStore local,
    required Map<String, TableStore> stores,
    required ConnectionStatus connection,
    required void Function(Set<String> tabelle) onTablesChanged,
  })  : _local = local,
        _stores = stores,
        _connection = connection,
        _onTablesChanged = onTablesChanged;

  final LocalStore _local;
  final Map<String, TableStore> _stores;
  final ConnectionStatus _connection;
  final void Function(Set<String> tabelle) _onTablesChanged;

  static const Duration _baseRetry = Duration(seconds: 2);
  static const Duration _maxRetry = Duration(seconds: 120);

  Future<void>? _inCorso; // flush attualmente in esecuzione
  int _pendingRetryStep = 0; // passo del backoff
  Timer? _retryTimer;

  /// Svuota la coda. Rientrante: se è già in corso, restituisce il flush
  /// corrente invece di avviarne un secondo.
  Future<void> flush() {
    if (kIsWeb) return Future.value();
    final corrente = _inCorso;
    if (corrente != null) return corrente;

    final futuro = _flushInterno();
    _inCorso = futuro;
    // Non propagare un errore non gestito dalla Future condivisa.
    futuro.whenComplete(() {
      if (identical(_inCorso, futuro)) _inCorso = null;
    });
    return futuro;
  }

  Future<void> _flushInterno() async {
    final tabelleDaRinfrescare = <String>{};
    try {
      while (true) {
        final coda = await _local.pendingMutations();
        if (coda.isEmpty) break;

        final m = coda.first; // FIFO
        final store = _stores[m.table];
        if (store == null) {
          await _local.markFailed(m.id, 'Tabella sconosciuta: ${m.table}');
          continue;
        }

        await _local.incrementAttempts(m.id);
        try {
          await store.push(m);
          await _local.removeMutation(m.id);
          tabelleDaRinfrescare.add(m.table);
          _connection.setOffline(false);
          _pendingRetryStep = 0; // backoff azzerato sull'invio riuscito
        } on NetworkFailure {
          _connection.setOffline(true);
          break; // riprova quando torna la rete
        } on RetryableFailure {
          _scheduleRetry();
          break;
        } on RejectedWriteException catch (e) {
          final dettaglio = '${e.message} ${e.risposta}'.trim();
          await _local.markFailed(m.id, dettaglio);
          // non interrompe: si passa alla successiva
        } on DataException catch (e) {
          await _local.markFailed(m.id, e.message);
        }
      }

      // Refetch verificato delle tabelle modificate, PRIMA di notificare:
      // la cache conteneva il dato precedente alle mutazioni.
      for (final tabella in tabelleDaRinfrescare) {
        try {
          await _stores[tabella]!.getAllRows();
        } on NetworkFailure {
          // Il flush è appena riuscito: al massimo la cache resta indietro di
          // un ciclo, e il prossimo accesso la riallinea.
        } on DataException {
          // Errore di lettura non di rete: non nasconderlo al prossimo giro,
          // ma non deve far fallire l'intero flush già completato.
        }
      }
    } finally {
      final pending = await _local.pendingCount();
      final failed = await _local.failedCount();
      _connection.setQueueCounts(pending, failed);
      if (tabelleDaRinfrescare.isNotEmpty) {
        _onTablesChanged(tabelleDaRinfrescare);
      }
    }
  }

  void _scheduleRetry() {
    // Backoff esponenziale con tetto: il timer riprova anche se
    // `connectivity_plus` non rileva il cambio di rete.
    final secondi = _baseRetry.inSeconds * (1 << _pendingRetryStep.clamp(0, 6));
    _pendingRetryStep++;
    var attesa = Duration(seconds: secondi);
    if (attesa > _maxRetry) attesa = _maxRetry;
    _retryTimer?.cancel();
    _retryTimer = Timer(attesa, () {
      flush();
    });
  }

  /// Libera il timer di retry (shutdown / logout).
  void dispose() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }
}