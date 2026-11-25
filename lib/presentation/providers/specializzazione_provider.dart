import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_specializzazione_repository.dart';
import 'package:informatoreMS20/data/repositories/specializzazione_repository.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';

/// Repository specializzazioni.
final specializzazioneRepositoryProvider =
    Provider<SpecializzazioneRepository>((ref) {
  return SupabaseSpecializzazioneRepository(
      ref.watch(tableStoreProvider('specializzazioni')));
});

/// Provider che espone la lista delle specializzazioni.
final specializzazioneProvider =
    FutureProvider<List<Specializzazione>>((ref) async {
  ref.watch(datiVersionProvider);
  final repo = ref.watch(specializzazioneRepositoryProvider);
  return repo.getAll();
});

/// Provider per salvare una specializzazione (scrive solo `nome`, come prima).
final salvaSpecializzazioneProvider = Provider((ref) {
  return (Specializzazione spec) async {
    final repo = ref.read(specializzazioneRepositoryProvider);
    final result = await repo.save(spec);
    ref.invalidate(specializzazioneProvider);
    return result;
  };
});

/// Provider per aggiornare una specializzazione (scrive solo `nome`).
final aggiornaSpecializzazioneProvider = Provider((ref) {
  return (Specializzazione spec) async {
    final repo = ref.read(specializzazioneRepositoryProvider);
    final result = await repo.update(spec);
    ref.invalidate(specializzazioneProvider);
    return result;
  };
});

/// Provider che mappa specializzazioneId -> Specializzazione.
final specializzazioneByIdProvider =
    Provider<Map<String, Specializzazione>>((ref) {
  final async = ref.watch(specializzazioneProvider);
  return {
    for (final s in (async.valueOrNull ?? [])) s.id: s,
  };
});

/// Provider per eliminare una specializzazione.
final eliminaSpecializzazioneProvider = Provider((ref) {
  return (String id) async {
    final repo = ref.read(specializzazioneRepositoryProvider);
    final result = await repo.delete(id);
    ref.invalidate(specializzazioneProvider);
    return result;
  };
});