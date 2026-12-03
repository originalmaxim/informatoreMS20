import 'package:informatoreMS20/core/models/asl.dart';
import 'package:informatoreMS20/data/local/local_store.dart';

/// Contratto per il repository delle ASL.
abstract class AslRepository {
  Future<List<Asl>> getAll();
  Future<WriteResult> save(Asl asl);

  /// Aggiorna la descrizione di una ASL esistente.
  ///
  /// Il `codice` è la chiave primaria ed è referenziato da
  /// `distretti.codiceAsl`: resta invariato, quindi i distretti che la
  /// puntano continuano a risolverla.
  Future<WriteResult> update(Asl asl);

  Future<WriteResult> delete(int codice);
}