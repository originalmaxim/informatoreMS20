import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/asl.dart';
import 'package:informatoreMS20/data/repositories/asl_repository.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_asl_repository.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';

/// Repository ASL.
final aslRepositoryProvider = Provider<AslRepository>((ref) {
  return SupabaseAslRepository(ref.watch(tableStoreProvider('asl')));
});

/// Provider che espone la lista delle ASL.
final aslProvider = FutureProvider<List<Asl>>((ref) async {
  ref.watch(datiVersionProvider);
  final repo = ref.watch(aslRepositoryProvider);
  return repo.getAll();
});

/// Provider che mappa codice -> Asl.
final aslByCodiceProvider = Provider<Map<int, Asl>>((ref) {
  final async = ref.watch(aslProvider);
  return {
    for (final a in (async.valueOrNull ?? [])) a.codice: a,
  };
});

/// Provider per salvare un'ASL.
final salvaAslProvider = Provider((ref) {
  return (Asl asl) async {
    final repo = ref.read(aslRepositoryProvider);
    final result = await repo.save(asl);
    ref.invalidate(aslProvider);
    return result;
  };
});

/// Provider per aggiornare una ASL esistente.
final aggiornaAslProvider = Provider((ref) {
  return (Asl asl) async {
    final repo = ref.read(aslRepositoryProvider);
    final result = await repo.update(asl);
    ref.invalidate(aslProvider);
    return result;
  };
});

/// Provider per eliminare un'ASL.
final eliminaAslProvider = Provider((ref) {
  return (int codice) async {
    final repo = ref.read(aslRepositoryProvider);
    final result = await repo.delete(codice);
    ref.invalidate(aslProvider);
    return result;
  };
});