import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_zona_repository.dart';
import 'package:informatoreMS20/data/repositories/zona_repository.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';

/// Repository zone.
final zonaRepositoryProvider = Provider<ZonaRepository>((ref) {
  return SupabaseZonaRepository(ref.watch(tableStoreProvider('zone')));
});

/// Provider che espone la lista delle zone.
final zoneProvider = FutureProvider<List<Zona>>((ref) async {
  ref.watch(datiVersionProvider);
  final repo = ref.watch(zonaRepositoryProvider);
  return repo.getAll();
});

/// Provider che mappa zonaId -> Zona.
final zonaByIdProvider = Provider<Map<String, Zona>>((ref) {
  final async = ref.watch(zoneProvider);
  return {
    for (final z in (async.valueOrNull ?? [])) z.id: z,
  };
});

/// Provider per salvare una zona.
final salvaZonaProvider = Provider((ref) {
  return (Zona zona) async {
    final repo = ref.read(zonaRepositoryProvider);
    final result = await repo.save(zona);
    ref.invalidate(zoneProvider);
    return result;
  };
});

/// Provider per eliminare una zona.
final eliminaZonaProvider = Provider((ref) {
  return (String id) async {
    final repo = ref.read(zonaRepositoryProvider);
    final result = await repo.delete(id);
    ref.invalidate(zoneProvider);
    return result;
  };
});