import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/repositories/calendario_repository.dart';
import 'package:informatoreMS20/data/store/table_store.dart';
import 'package:uuid/uuid.dart';

/// Repository Supabase per il calendario appuntamenti.
class SupabaseCalendarioRepository implements CalendarioRepository {
  SupabaseCalendarioRepository(this._store);
  final TableStore _store;

  @override
  Future<List<CalendarioAppuntamento>> getAll() async {
    final rows = await _store.getAllRows();
    return rows.map(CalendarioAppuntamento.fromJson).toList();
  }

  @override
  Future<WriteResult> save(CalendarioAppuntamento appuntamento) {
    // Firestore generava l'id con doc(); qui serve un id client-side esplicito
    // quando l'oggetto viene creato in memoria (es. "aggiungi appuntamento").
    final id = appuntamento.id.isEmpty ? const Uuid().v4() : appuntamento.id;
    final json = appuntamento.toJson();
    json['id'] = id;
    return _store.write(Mutation.upsert(_store.table, _store.pk, json));
  }

  @override
  Future<WriteResult> updateStato(String id, StatoCalendario nuovoStato) {
    return _store.write(
      Mutation.update(_store.table, _store.pk, id, {'stato': nuovoStato.name}),
    );
  }

  @override
  Future<WriteResult> delete(String id) {
    return _store.write(
      Mutation.delete(_store.table, _store.pk, id),
    );
  }
}