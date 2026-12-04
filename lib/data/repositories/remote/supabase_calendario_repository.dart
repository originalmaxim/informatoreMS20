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
  Future<WriteResult> update(CalendarioAppuntamento appuntamento) {
    // La riga esiste già: si aggiornano solo i campi, senza toccare la chiave.
    final json = appuntamento.toJson();
    json.remove('id');
    return _store.write(
      Mutation.update(_store.table, _store.pk, appuntamento.id, json),
    );
  }

  @override
  Future<WriteResult> updateStato(String id, StatoCalendario nuovoStato) {
    return _store.write(
      Mutation.update(_store.table, _store.pk, id, {'stato': nuovoStato.name}),
    );
  }

  /// Cancellazione condizionata.
  ///
  /// I proposti sono generati dallo scheduler in memoria e non esistono in
  /// tabella: per loro non si costruisce nemmeno la mutazione, perché una
  /// `DELETE ... WHERE id = <uuid effimero>` non cancella nulla e, marcata
  /// "failed", resterebbe appesa in coda per sempre (le operazioni pendenti non
  /// si eliminano da sole). Si risponde "fatto" e basta.
  ///
  /// Per una riga vera (concordato/confermato/fatto/annullato) la mutazione si
  /// costruisce come prima.
  @override
  Future<WriteResult> delete(String id) async {
    final righe = await _store.getAllRows();
    final esiste = righe.any((r) => r['id'].toString() == id);
    if (!esiste) {
      return const WriteResult(mutationId: '', synced: true);
    }
    return _store.write(
      Mutation.delete(_store.table, _store.pk, id),
    );
  }
}