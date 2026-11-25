import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/data/local/local_store.dart';

/// Contratto per il repository dei distretti.
abstract class DistrettoRepository {
  Future<List<Distretto>> getAll();
  Future<WriteResult> save(Distretto distretto);
  Future<WriteResult> delete(int codice);
  Future<List<Distretto>> getByAsl(int codiceAsl);
}