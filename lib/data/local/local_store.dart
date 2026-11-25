import 'package:informatoreMS20/data/local/mutation.dart';

/// Istantanea del server letta dalla cache locale.
class CachedRows {
  const CachedRows(this.rows, this.updatedAt);
  final List<Map<String, dynamic>> rows;
  final DateTime updatedAt;
}

/// Esito di una scrittura, restituito al chiamante.
class WriteResult {
  const WriteResult({required this.mutationId, required this.synced});

  /// Id della mutazione accodata. Sempre valorizzato.
  final String mutationId;

  /// true  = il server ha già confermato (web, o scrittura andata a buon fine).
  /// false = è in coda, verrà inviata dal sync.
  final bool synced;
}

/// Persistenza locale: cache di lettura + coda di scrittura.
abstract class LocalStore {
  // --- cache (istantanea server) ---
  Future<void> putSnapshot(String table, List<Map<String, dynamic>> rows);
  Future<CachedRows?> getSnapshot(String table, {required Duration maxAge});
  Future<void> clearSnapshot(String table);

  // --- coda mutazioni ---
  Future<void> enqueue(Mutation m);
  Future<List<Mutation>> pendingMutations(); // solo stato 'pending', ordine seq
  Future<List<Mutation>> failedMutations();
  Future<int> pendingCount();
  Future<int> failedCount();
  Future<Mutation?> mutationById(String id);
  Future<void> removeMutation(String id);
  Future<void> markFailed(String id, String errore);
  Future<void> incrementAttempts(String id);
  Future<void> requeueFailed(String id); // 'failed' -> 'pending', azzera tentativi
  Future<void> clearMutations(); // logout
}

/// Nessuna persistenza (web): la coda risulta sempre vuota.
///
/// Una scrittura offline su web deve fallire subito con `OfflineWriteException`:
/// è `TableStore` a gestirlo, qui non c'è nulla da conservare.
class EphemeralStore implements LocalStore {
  @override
  Future<void> putSnapshot(String table, List<Map<String, dynamic>> rows) async {}

  @override
  Future<CachedRows?> getSnapshot(
    String table, {
    required Duration maxAge,
  }) async =>
      null;

  @override
  Future<void> clearSnapshot(String table) async {}

  @override
  Future<void> enqueue(Mutation m) async {}

  @override
  Future<List<Mutation>> pendingMutations() async => const [];

  @override
  Future<List<Mutation>> failedMutations() async => const [];

  @override
  Future<int> pendingCount() async => 0;

  @override
  Future<int> failedCount() async => 0;

  @override
  Future<Mutation?> mutationById(String id) async => null;

  @override
  Future<void> removeMutation(String id) async {}

  @override
  Future<void> markFailed(String id, String errore) async {}

  @override
  Future<void> incrementAttempts(String id) async {}

  @override
  Future<void> requeueFailed(String id) async {}

  @override
  Future<void> clearMutations() async {}
}