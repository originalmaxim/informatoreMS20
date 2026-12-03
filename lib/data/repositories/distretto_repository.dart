import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/data/local/local_store.dart';

/// Contratto per il repository dei distretti.
abstract class DistrettoRepository {
  Future<List<Distretto>> getAll();
  Future<WriteResult> save(Distretto distretto);

  /// Aggiorna i campi modificabili di un distretto esistente.
  ///
  /// Il `codice` è la chiave primaria ed è anche il valore referenziato da
  /// `fasceOrarie.distrettoId`: non viene mai riscritto, quindi le fasce che
  /// puntano al distretto continuano a risolverlo. È la via normale per
  /// correggere un distretto (eliminare e reinserire cambierebbe il codice e
  /// il vincolo `on delete restrict` lo bloccherebbe con fasce collegate).
  Future<WriteResult> update(Distretto distretto);

  Future<WriteResult> delete(int codice);
  Future<List<Distretto>> getByAsl(int codiceAsl);
}