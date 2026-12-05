import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/repositories/distretto_repository.dart';
import 'package:informatoreMS20/data/store/table_store.dart';

/// Repository Supabase per i distretti.
class SupabaseDistrettoRepository implements DistrettoRepository {
  SupabaseDistrettoRepository(this._store);
  final TableStore _store;

  @override
  Future<List<Distretto>> getAll() async {
    final rows = await _store.getAllRows();
    return rows.map(Distretto.fromJson).toList()
      ..sort((a, b) => a.codice.compareTo(b.codice));
  }

  @override
  Future<WriteResult> save(Distretto distretto) {
    // Riga completa: `nrDistretto` è NOT NULL nello schema, e l'oggetto
    // arriva sempre valorizzato dal form.
    return _store.write(
      Mutation.upsert(_store.table, _store.pk, distretto.toJson()),
    );
  }

  /// Scrive solo i campi del form: `codice` resta quello di prima, perché è
  /// la chiave primaria e il valore puntato da `fasceOrarie.distrettoId`.
  /// `update` e non `upsert` proprio per non riscrivere la chiave.
  @override
  Future<WriteResult> update(Distretto distretto) {
    return _store.write(
      Mutation.update(_store.table, _store.pk, distretto.codice.toString(), {
        'nrDistretto': distretto.nrDistretto,
        'nome': distretto.nome,
        'descrizione': distretto.descrizione,
        'codiceAsl': distretto.codiceAsl,
      }),
    );
  }

  @override
  Future<WriteResult> delete(int codice) {
    return _store.write(
      Mutation.delete(_store.table, _store.pk, codice.toString()),
    );
  }

  /// Filtro in memoria: funziona anche offline e non può essere troncato.
  @override
  Future<List<Distretto>> getByAsl(int codiceAsl) async {
    final all = await getAll();
    return all.where((d) => d.codiceAsl == codiceAsl).toList()
      ..sort((a, b) => a.codice.compareTo(b.codice));
  }
}