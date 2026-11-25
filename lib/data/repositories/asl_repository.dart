import 'package:informatoreMS20/core/models/asl.dart';
import 'package:informatoreMS20/data/local/local_store.dart';

/// Contratto per il repository delle ASL.
abstract class AslRepository {
  Future<List<Asl>> getAll();
  Future<WriteResult> save(Asl asl);
  Future<WriteResult> delete(int codice);
}