import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/repositories/area_repository.dart';
import 'package:informatoreMS20/data/store/table_store.dart';

/// Repository Supabase per le aree.
class SupabaseAreaRepository implements AreaRepository {
  SupabaseAreaRepository(this._store);
  final TableStore _store;

  @override
  Future<List<Area>> getAll() async {
    final rows = await _store.getAllRows();
    return rows
        .map((row) => Area(
              id: row['id'] as String,
              nome: row['Area'] as String? ?? '',
            ))
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
  }

  @override
  Future<WriteResult> save(Area area) {
    // La colonna si chiama "Area" (maiuscola) esattamente come il campo
    // Firestore: la mappa è esplicita per non dimenticarlo.
    return _store.write(
      Mutation.upsert(_store.table, _store.pk, {
        'id': area.id,
        'Area': area.nome,
      }),
    );
  }

  @override
  Future<WriteResult> delete(String id) {
    return _store.write(
      Mutation.delete(_store.table, _store.pk, id),
    );
  }
}