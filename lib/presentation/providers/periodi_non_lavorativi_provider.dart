import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/periodo_non_lavorativo.dart';
import 'package:informatoreMS20/data/repositories/periodo_non_lavorativo_repository.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_periodo_non_lavorativo_repository.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';

/// Repository periodi non lavorativi.
final periodoNonLavorativoRepositoryProvider =
    Provider<PeriodoNonLavorativoRepository>((ref) {
  return SupabasePeriodoNonLavorativoRepository(
    ref.watch(tableStoreProvider('periodi_non_lavorativi')),
  );
});

/// Tutti i periodi di stop, in ordine di data di inizio.
final periodiNonLavorativiProvider =
    FutureProvider<List<PeriodoNonLavorativo>>((ref) async {
  ref.watch(datiVersionProvider);
  final repo = ref.watch(periodoNonLavorativoRepositoryProvider);
  return repo.getAll();
});

/// Giorni coperti da un periodo di stop, come set di giorni interi.
///
/// Lo scheduler e il Calendario chiedono solo "questo giorno si lavora?":
/// pre-calcolare l'insieme evita di scandire la lista dei periodi per ogni
/// data candidata. Un periodo lungo (ferie di un mese) contribuisce con tutti
/// i suoi giorni.
Set<DateTime> calcolaGiorniNonLavorativi(List<PeriodoNonLavorativo> periodi) {
  final giorni = <DateTime>{};
  for (final p in periodi) {
    var g = DateTime(p.dataInizio.year, p.dataInizio.month, p.dataInizio.day);
    while (!g.isAfter(p.dataFine)) {
      giorni.add(g);
      g = DateTime(g.year, g.month, g.day + 1);
    }
  }
  return giorni;
}

final giorniNonLavorativiProvider = Provider<Set<DateTime>>((ref) {
  final async = ref.watch(periodiNonLavorativiProvider);
  return calcolaGiorniNonLavorativi(
    async.valueOrNull ?? const <PeriodoNonLavorativo>[],
  );
});

/// Provider per salvare un periodo.
final salvaPeriodoNonLavorativoProvider = Provider((ref) {
  return (PeriodoNonLavorativo periodo) async {
    final repo = ref.read(periodoNonLavorativoRepositoryProvider);
    final result = await repo.save(periodo);
    ref.invalidate(periodiNonLavorativiProvider);
    return result;
  };
});

/// Provider per eliminare un periodo.
final eliminaPeriodoNonLavorativoProvider = Provider((ref) {
  return (String id) async {
    final repo = ref.read(periodoNonLavorativoRepositoryProvider);
    final result = await repo.delete(id);
    ref.invalidate(periodiNonLavorativiProvider);
    return result;
  };
});
