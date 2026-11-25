import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/repositories/medico_repository.dart';
import 'package:informatoreMS20/data/store/table_store.dart';

/// Repository Supabase per i medici.
class SupabaseMedicoRepository implements MedicoRepository {
  SupabaseMedicoRepository(this._store);
  final TableStore _store;

  @override
  Future<List<Medico>> getAll() async {
    final rows = await _store.getAllRows();
    return rows.map(Medico.fromJson).toList();
  }

  @override
  Future<WriteResult> save(Medico medico) {
    return _store.write(
      Mutation.upsert(_store.table, _store.pk, medico.toJson()),
    );
  }

  @override
  Future<WriteResult> delete(String id) {
    return _store.write(
      Mutation.delete(_store.table, _store.pk, id),
    );
  }
}