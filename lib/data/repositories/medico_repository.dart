import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/data/local/local_store.dart';

/// Contratto per il repository dei medici.
abstract class MedicoRepository {
  Future<List<Medico>> getAll();
  Future<WriteResult> save(Medico medico);
  Future<WriteResult> delete(String id);
}