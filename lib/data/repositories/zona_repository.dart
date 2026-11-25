import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/data/local/local_store.dart';

/// Contratto per il repository zone.
abstract class ZonaRepository {
  Future<List<Zona>> getAll();
  Future<WriteResult> save(Zona zona);
  Future<WriteResult> delete(String id);
}