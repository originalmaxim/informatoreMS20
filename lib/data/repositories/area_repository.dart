import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/data/local/local_store.dart';

/// Contratto per il repository delle aree.
abstract class AreaRepository {
  Future<List<Area>> getAll();
  Future<WriteResult> save(Area area);
  Future<WriteResult> delete(String id);
}