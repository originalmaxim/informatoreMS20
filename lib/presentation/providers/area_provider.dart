import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/data/repositories/area_repository.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_area_repository.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';

/// Repository aree.
final areaRepositoryProvider = Provider<AreaRepository>((ref) {
  return SupabaseAreaRepository(ref.watch(tableStoreProvider('aree')));
});

/// Provider che espone la lista delle aree, in **ordine alfabetico**.
///
/// I repository ordinano per chiave (l'id `A001`, `A002`…), che così vanno
/// in ordine di inserimento, non alfabetico. Qui si riordina per nome:
/// l'ordine vale per tutte le liste che mostrano le aree (anagrafica medico,
/// schermata Aree, filtro di Pianifica), così ognuna non deve riordinarsi.
final areaProvider = FutureProvider<List<Area>>((ref) async {
  ref.watch(datiVersionProvider);
  final repo = ref.watch(areaRepositoryProvider);
  final aree = await repo.getAll();
  aree.sort(
    (a, b) => a.etichetta.toLowerCase().compareTo(b.etichetta.toLowerCase()),
  );
  return aree;
});

/// Provider che mappa id -> Area.
final areaByIdProvider = Provider<Map<String, Area>>((ref) {
  final async = ref.watch(areaProvider);
  return {
    for (final a in (async.valueOrNull ?? [])) a.id: a,
  };
});

/// Prossimo codice area libero: max tra i codici esistenti (id "A…",
/// esclusa la sentinella '0000') + 1. Lista vuota -> 1.
/// Il codice viene formattato come 'A' + 3 cifre (es. 52 -> 'A052').
final prossimoCodiceAreaProvider = Provider<int>((ref) {
  final async = ref.watch(areaProvider);
  var maxCodice = 0;
  for (final a in (async.valueOrNull ?? [])) {
    if (a.id.startsWith('A')) {
      final codice = int.tryParse(a.id.substring(1));
      if (codice != null && codice > maxCodice) {
        maxCodice = codice;
      }
    }
  }
  return maxCodice + 1;
});

/// Provider per salvare un'area.
final salvaAreaProvider = Provider((ref) {
  return (Area area) async {
    final repo = ref.read(areaRepositoryProvider);
    final result = await repo.save(area);
    ref.invalidate(areaProvider);
    return result;
  };
});

/// Provider per eliminare un'area.
final eliminaAreaProvider = Provider((ref) {
  return (String id) async {
    final repo = ref.read(areaRepositoryProvider);
    final result = await repo.delete(id);
    ref.invalidate(areaProvider);
    return result;
  };
});

/// Provider che tiene lo stato delle aree selezionate (set di id).
final areeSelezionateProvider =
    StateNotifierProvider<AreeSelezionateNotifier, Set<String>>((ref) {
  return AreeSelezionateNotifier();
});

class AreeSelezionateNotifier extends StateNotifier<Set<String>> {
  AreeSelezionateNotifier() : super({});

  void toggle(String areaId) {
    if (state.contains(areaId)) {
      state = {...state}..remove(areaId);
    } else {
      state = {...state, areaId};
    }
  }

  void replaceAll(Set<String> nuove) => state = {...nuove};

  void clearAll() => state = {};

  void selectAll(List<Area> aree) => state = aree.map((a) => a.id).toSet();
}