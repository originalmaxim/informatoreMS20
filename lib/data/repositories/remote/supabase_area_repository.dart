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
        .map((row) {
          // `Nome` è il nome breve, `Area` la descrizione estesa: colonne
          // fisiche maiuscole, come i vecchi campi Firestore. Il fallback
          // incrociato copre le righe in cui una delle due è ancora vuota.
          final area = row['Area'] as String? ?? '';
          final nome = row['Nome'] as String? ?? '';
          return Area(
            id: row['id'] as String,
            nome: nome.isNotEmpty ? nome : area,
            descrizione: area.isNotEmpty ? area : nome,
          );
        })
        .toList()
      ..sort((a, b) => a.id.compareTo(b.id));
  }

  @override
  Future<WriteResult> save(Area area) {
    // Entrambe le colonne sono scritte: `Area` (descrizione) è NOT NULL nello
    // schema, e l'editor permite di modificarle entrambe.
    return _store.write(
      Mutation.upsert(_store.table, _store.pk, {
        'id': area.id,
        ...area.toJson(),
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