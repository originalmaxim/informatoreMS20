import 'package:informatoreMS20/core/models/periodo_non_lavorativo.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/repositories/periodo_non_lavorativo_repository.dart';
import 'package:informatoreMS20/data/store/table_store.dart';

/// Repository Supabase per i periodi non lavorativi.
class SupabasePeriodoNonLavorativoRepository
    implements PeriodoNonLavorativoRepository {
  SupabasePeriodoNonLavorativoRepository(this._store);
  final TableStore _store;

  @override
  Future<List<PeriodoNonLavorativo>> getAll() async {
    final rows = await _store.getAllRows();
    final lista = rows.map(PeriodoNonLavorativo.fromJson).toList();
    lista.sort((a, b) => a.dataInizio.compareTo(b.dataInizio));
    return lista;
  }

  @override
  Future<WriteResult> save(PeriodoNonLavorativo periodo) {
    return _store.write(
      Mutation.upsert(_store.table, _store.pk, periodo.toJson()),
    );
  }

  @override
  Future<WriteResult> delete(String id) {
    return _store.write(
      Mutation.delete(_store.table, _store.pk, id),
    );
  }
}
