import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/repositories/zona_repository.dart';
import 'package:informatoreMS20/data/store/table_store.dart';

/// Repository Supabase per le zone.
class SupabaseZonaRepository implements ZonaRepository {
  SupabaseZonaRepository(this._store);
  final TableStore _store;

  @override
  Future<List<Zona>> getAll() async {
    final rows = await _store.getAllRows();
    return rows.map(Zona.fromJson).toList();
  }

  @override
  Future<WriteResult> save(Zona zona) {
    return _store.write(
      Mutation.upsert(_store.table, _store.pk, zona.toJson()),
    );
  }

  @override
  Future<WriteResult> delete(String id) {
    return _store.write(
      Mutation.delete(_store.table, _store.pk, id),
    );
  }
}