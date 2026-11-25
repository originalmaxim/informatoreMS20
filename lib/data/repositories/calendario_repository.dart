import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/data/local/local_store.dart';

/// Contratto per il repository del calendario appuntamenti.
abstract class CalendarioRepository {
  Future<List<CalendarioAppuntamento>> getAll();
  Future<WriteResult> save(CalendarioAppuntamento appuntamento);
  Future<WriteResult> updateStato(String id, StatoCalendario nuovoStato);
  Future<WriteResult> delete(String id);
}