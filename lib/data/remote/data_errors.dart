import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Errore del layer dati.
class DataException implements Exception {
  DataException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Il server ha dichiarato un totale diverso dalle righe scaricate.
class PartialDataException extends DataException {
  PartialDataException({
    required this.table,
    required this.expected,
    required this.received,
  }) : super(
          'Lettura incompleta della tabella "$table": il server dichiara $expected righe, '
          'ne sono state ricevute $received. Operazione interrotta per non lavorare '
          'su dati parziali.',
        );
  final String table;
  final int expected;
  final int received;
}

/// Server irraggiungibile (timeout, connessione assente).
/// Unico caso in cui si usa la cache e in cui la coda resta in attesa.
class NetworkFailure extends DataException {
  NetworkFailure(super.message, this.cause);
  final Object cause;
}

/// Errore temporaneo lato server (5xx, 429): si ritenta, ma NON si usa la cache.
class RetryableFailure extends DataException {
  RetryableFailure(super.message, this.statusCode);
  final int statusCode;
}

/// Il server ha rifiutato la scrittura (permessi, vincoli, dati non validi).
/// Non si ritenta: l'operazione va in stato "fallita" e va mostrata all'utente.
class RejectedWriteException extends DataException {
  RejectedWriteException(super.message, this.statusCode, this.risposta);
  final int statusCode;
  final String risposta;
}

/// Web: si è tentato di scrivere senza rete (nessuna coda disponibile).
class OfflineWriteException extends DataException {
  OfflineWriteException(super.message);
}

/// Classificazione degli errori, in un solo punto.
///
/// La distinzione che conta è una sola: `NetworkFailure` (si può usare la cache,
/// la coda aspetta) contro tutto il resto (l'errore risale sempre).
DataException classifyError(Object error) {
  if (error is DataException) return error;

  if (error is TimeoutException) {
    return NetworkFailure('Timeout nella comunicazione con il server.', error);
  }
  // Su IO `http` avvolge SocketException in una ClientException
  // (`_ClientSocketException`), quindi questo ramo copre anche l'assenza di rete.
  if (error is http.ClientException) {
    return NetworkFailure('Rete non disponibile: ${error.message}', error);
  }
  if (error is AuthException) {
    // Gli errori di autenticazione non sono di rete né di scrittura: risalgono.
    return DataException('Errore di autenticazione: ${error.message}');
  }
  if (error is PostgrestException) {
    final status = error.code == null ? 0 : int.tryParse(error.code!) ?? 0;
    if (status >= 500 || status == 429) {
      return RetryableFailure(error.message, status);
    }
    // Violazione di foreign key (SQLSTATE 23503): PostgREST la riporta come
    // 409 con "violates foreign key constraint" nel dettaglio. Il messaggio
    // grezzo del database non è utile all'utente.
    final dettaglio = '${error.message} ${error.details ?? ''} ${error.hint ?? ''}';
    if (status == 409 && dettaglio.toLowerCase().contains('foreign key')) {
      return RejectedWriteException(
        'Operazione rifiutata: ci sono dati collegati a questo elemento. '
        'Rimuovi o riassegna prima i record che lo utilizzano '
        '(appuntamenti, fasce orarie o medici dipendenti).',
        status,
        dettaglio,
      );
    }
    return RejectedWriteException(
      error.message,
      status,
      (error.details ?? error.hint ?? '').toString(),
    );
  }
  return DataException('Errore inatteso: $error');
}