import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/repositories/specializzazione_repository.dart';
import 'package:informatoreMS20/data/store/table_store.dart';

/// Repository Supabase per le specializzazioni.
class SupabaseSpecializzazioneRepository implements SpecializzazioneRepository {
  SupabaseSpecializzazioneRepository(this._store);
  final TableStore _store;

  @override
  Future<List<Specializzazione>> getAll() async {
    final rows = await _store.getAllRows();
    return rows
        .map((row) => Specializzazione.fromJson({
              'id': row['id'],
              'nome': row['nome'],
              'icona': row['icona'],
            }))
        .toList();
  }

  /// Come oggi il salvataggio scrive **solo** `nome`.
  @override
  Future<WriteResult> save(Specializzazione s) {
    return _store.write(
      Mutation.upsert(_store.table, _store.pk, {
        'id': s.id,
        'nome': s.nome,
      }),
    );
  }

  /// Come oggi l'aggiornamento scrive **solo** `nome`.
  @override
  Future<WriteResult> update(Specializzazione s) {
    return _store.write(
      Mutation.update(_store.table, _store.pk, s.id, {'nome': s.nome}),
    );
  }

  @override
  Future<WriteResult> delete(String id) {
    return _store.write(
      Mutation.delete(_store.table, _store.pk, id),
    );
  }
}