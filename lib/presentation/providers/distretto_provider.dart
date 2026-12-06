import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/data/repositories/distretto_repository.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_distretto_repository.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';

/// Repository distretti.
final distrettoRepositoryProvider = Provider<DistrettoRepository>((ref) {
  return SupabaseDistrettoRepository(ref.watch(tableStoreProvider('distretti')));
});

/// Provider che espone la lista dei distretti, in **ordine alfabetico**.
///
/// Il repository ordina per `codice`, cioè per numero: in anagrafica medico
/// e in tutte le altre liste il distretto si cerca per nome, quindi il
/// numero è solo rumore. L'ordinamento resta qui e non nel repository perché
/// `distrettiByAslProvider` (chi ne ha bisogno per codice) riordina da sé.
final distrettoProvider = FutureProvider<List<Distretto>>((ref) async {
  ref.watch(datiVersionProvider);
  final repo = ref.watch(distrettoRepositoryProvider);
  final distretti = await repo.getAll();
  distretti.sort(
    (a, b) => a.etichetta.toLowerCase().compareTo(b.etichetta.toLowerCase()),
  );
  return distretti;
});

/// Provider che mappa codice -> Distretto.
final distrettoByCodiceProvider = Provider<Map<int, Distretto>>((ref) {
  final async = ref.watch(distrettoProvider);
  return {
    for (final d in (async.valueOrNull ?? [])) d.codice: d,
  };
});

/// Provider per ottenere i distretti filtrati per ASL.
final distrettiByAslProvider = Provider((ref) {
  return (int codiceAsl) {
    final distretti = ref.watch(distrettoProvider);
    return distretti.when(
      data: (list) => list.where((d) => d.codiceAsl == codiceAsl).toList(),
      loading: () => <Distretto>[],
      error: (_, __) => <Distretto>[],
    );
  };
});

/// Provider per salvare un distretto.
final salvaDistrettoProvider = Provider((ref) {
  return (Distretto distretto) async {
    final repo = ref.read(distrettoRepositoryProvider);
    final result = await repo.save(distretto);
    ref.invalidate(distrettoProvider);
    return result;
  };
});

/// Provider per aggiornare un distretto esistente.
final aggiornaDistrettoProvider = Provider((ref) {
  return (Distretto distretto) async {
    final repo = ref.read(distrettoRepositoryProvider);
    final result = await repo.update(distretto);
    ref.invalidate(distrettoProvider);
    return result;
  };
});

/// Provider per eliminare un distretto.
final eliminaDistrettoProvider = Provider((ref) {
  return (int codice) async {
    final repo = ref.read(distrettoRepositoryProvider);
    final result = await repo.delete(codice);
    ref.invalidate(distrettoProvider);
    return result;
  };
});