import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/repositories/fascia_oraria_repository.dart';
import 'package:informatoreMS20/data/store/table_store.dart';
import 'package:uuid/uuid.dart';

/// Repository Supabase per le fasce orarie.
class SupabaseFasciaOrariaRepository implements FasciaOrariaRepository {
  SupabaseFasciaOrariaRepository(this._store);
  final TableStore _store;

  @override
  Future<List<FasciaOraria>> getAll() async {
    final rows = await _store.getAllRows();
    return rows
        .map(FasciaOraria.fromJson)
        .where((fascia) => !fascia.deleted) // filtro soft-delete applicativo
        .toList()
      ..sort((a, b) {
        final cmp = a.idMedico.compareTo(b.idMedico);
        return cmp != 0 ? cmp : a.nr.compareTo(b.nr);
      });
  }

  /// Filtro in memoria: funziona anche offline e non può essere troncato.
  @override
  Future<List<FasciaOraria>> getByMedicoId(String medicoId) async {
    final all = await getAll();
    return all.where((f) => f.idMedico == medicoId).toList()
      ..sort((a, b) => a.nr.compareTo(b.nr));
  }

  @override
  Future<FasciaOraria?> getById(String id) async {
    final all = await getAll();
    for (final f in all) {
      if (f.id == id) return f;
    }
    return null;
  }

  @override
  Future<WriteResult> save(FasciaOraria fascia) {
    // Firestore generava l'id con doc(); qui serve un id client-side esplicito.
    final id = (fascia.id == null || fascia.id!.isEmpty)
        ? const Uuid().v4()
        : fascia.id!;
    final json = fascia.toJson();
    json['id'] = id;
    return _store.write(Mutation.upsert(_store.table, _store.pk, json));
  }

  /// Cancellazione FISICA della fascia.
///
/// Se esistono appuntamenti che la referenziano, la foreign key
/// `calendario_appuntamenti.fasciaOrariaId` la blocca e la scrittura viene
/// rifiutata: la fascia resta. Per toglierla dallo schedulatore mantenendola
/// per lo storico si usa invece `disattiva()` (flag `isFittizia`).
@override
Future<WriteResult> delete(String id) {
  return _store.write(
    Mutation.delete(_store.table, _store.pk, id),
  );
}
}