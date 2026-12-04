import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/data/local/local_store.dart';

/// Contratto per il repository del calendario appuntamenti.
abstract class CalendarioRepository {
  Future<List<CalendarioAppuntamento>> getAll();

  /// Inserisce o aggiorna una riga **che esiste già o deve esistere**: l'id è
  /// quello definitivo. Usato per un appuntamento nuovo creato dall'app e per
  /// un proposto che viene messo in tabella la prima volta.
  Future<WriteResult> save(CalendarioAppuntamento appuntamento);

  /// Aggiorna una riga che si presuppone **già in tabella** (UPDATE, non
  /// upsert). Se la riga non c'è, in PostgreSQL l'UPDATE non è un errore ma non
  /// tocca nulla: chi la usa deve prima essersi accertato che l'id esista.
  Future<WriteResult> update(CalendarioAppuntamento appuntamento);

  Future<WriteResult> updateStato(String id, StatoCalendario nuovoStato);

  /// Cancellazione di una riga salvata in tabella.
  ///
  /// Ritorna sempre un esito `synced: true`: se la riga non esiste (tipico per
  /// un appuntamento **proposto**, che è solo generato in memoria e non è mai
  /// stato scritto) non c'è nulla da cancellare, e non è un errore. Non
  /// solleva mai.
  Future<WriteResult> delete(String id);
}