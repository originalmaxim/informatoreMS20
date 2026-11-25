import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/data/local/local_store.dart';

/// Contratto per il repository delle fasce orarie.
abstract class FasciaOrariaRepository {
  /// Recupera tutte le fasce in un'unica lettura.
  /// Da preferire a `getByMedicoId` in loop, per evitare N+1.
  Future<List<FasciaOraria>> getAll();
  Future<List<FasciaOraria>> getByMedicoId(String medicoId);
  Future<FasciaOraria?> getById(String id);
  Future<WriteResult> save(FasciaOraria fascia);

  /// Cancellazione fisica. Il database la rifiuta se ci sono appuntamenti
  /// collegati (foreign key `ON DELETE RESTRICT`).
  Future<WriteResult> delete(String id);
}