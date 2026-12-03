import 'package:informatoreMS20/core/models/asl.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/repositories/asl_repository.dart';
import 'package:informatoreMS20/data/store/table_store.dart';

/// Repository Supabase per le ASL.
class SupabaseAslRepository implements AslRepository {
  SupabaseAslRepository(this._store);
  final TableStore _store;

  @override
  Future<List<Asl>> getAll() async {
    final rows = await _store.getAllRows();
    return rows.map(Asl.fromJson).toList()
      ..sort((a, b) => a.codice.compareTo(b.codice));
  }

  @override
  Future<WriteResult> save(Asl asl) {
    return _store.write(
      Mutation.upsert(_store.table, _store.pk, asl.toJson()),
    );
  }

  /// Scrive solo la descrizione: `codice` è la chiave primaria e il valore
  /// puntato da `distretti.codiceAsl`, quindi non va riscritto.
  @override
  Future<WriteResult> update(Asl asl) {
    return _store.write(
      Mutation.update(_store.table, _store.pk, asl.codice.toString(), {
        'descrizione': asl.descrizione,
      }),
    );
  }

  @override
  Future<WriteResult> delete(int codice) {
    return _store.write(
      Mutation.delete(_store.table, _store.pk, codice.toString()),
    );
  }
}