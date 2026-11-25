import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/data/local/local_store.dart';

/// Contratto per il repository delle specializzazioni.
abstract class SpecializzazioneRepository {
  Future<List<Specializzazione>> getAll();
  Future<WriteResult> save(Specializzazione s);
  Future<WriteResult> update(Specializzazione s);
  Future<WriteResult> delete(String id);
}