import 'package:informatoreMS20/core/models/periodo_non_lavorativo.dart';
import 'package:informatoreMS20/data/local/local_store.dart';

/// Contratto per il repository dei periodi non lavorativi.
abstract class PeriodoNonLavorativoRepository {
  Future<List<PeriodoNonLavorativo>> getAll();
  Future<WriteResult> save(PeriodoNonLavorativo periodo);
  Future<WriteResult> delete(String id);
}
