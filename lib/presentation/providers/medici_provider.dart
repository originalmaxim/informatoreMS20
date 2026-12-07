import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/data/repositories/fascia_oraria_repository.dart';
import 'package:informatoreMS20/data/repositories/medico_repository.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_fascia_oraria_repository.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_medico_repository.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_selezionate_provider.dart';

/// Repository medici.
final medicoRepositoryProvider = Provider<MedicoRepository>((ref) {
  return SupabaseMedicoRepository(ref.watch(tableStoreProvider('medici')));
});

/// Provider che espone **tutti** i medici, compresi i disattivati.
///
/// È la base: serve a risolvere il nome negli appuntamenti (anche storici di
/// un medico spento) e alla scheda Medici quando si vogliono vedere anche i
/// disattivati. Chi deve proporre o far scegliere un medico usa
/// [mediciAttiviProvider].
final mediciProvider = FutureProvider<List<Medico>>((ref) async {
  ref.watch(datiVersionProvider);
  final repo = ref.watch(medicoRepositoryProvider);
  return repo.getAll();
});

/// Solo i medici **attivi** (`disattivato == false`).
///
/// È la lista che usa lo scheduler (`calendarioProvider`) e il picker del
/// "Nuovo appuntamento": un medico spento non si propone e non si può
/// selezionare. Gli appuntamenti che ha già restano nella tabella e si
/// vedono lo stesso, perché arrivano da `calendarioRepository.getAll()`.
final mediciAttiviProvider = FutureProvider<List<Medico>>((ref) async {
  final tutti = await ref.watch(mediciProvider.future);
  return [for (final m in tutti) if (!m.disattivato) m];
});

/// Provider per salvare un medico.
final salvaMedicoProvider = Provider((ref) {
  return (Medico medico) async {
    final repo = ref.read(medicoRepositoryProvider);
    final result = await repo.save(medico);
    ref.invalidate(mediciProvider);
    return result;  };
});

/// Provider per eliminare un medico.
final eliminaMedicoProvider = Provider((ref) {
  return (String id) async {
    final repo = ref.read(medicoRepositoryProvider);
    final result = await repo.delete(id);
    ref.invalidate(mediciProvider);
    return result;
  };
});

/// Repository fasce orarie.
final fasciaOrariaRepositoryProvider = Provider<FasciaOrariaRepository>((ref) {
  return SupabaseFasciaOrariaRepository(
      ref.watch(tableStoreProvider('fasceOrarie')));
});

/// Provider che espone tutte le fasce orarie.
///
/// Una singola lettura della tabella: con 204 medici il vecchio pattern N+1
/// causava freeze di 30+ secondi all'avvio.
final fasceOrarieProvider = FutureProvider<List<FasciaOraria>>((ref) async {
  ref.watch(datiVersionProvider);
  final repo = ref.watch(fasciaOrariaRepositoryProvider);
  return repo.getAll();
});

/// Provider per salvare una fascia oraria.
final salvaFasciaOrariaProvider = Provider((ref) {
  return (FasciaOraria fascia) async {
    final repo = ref.read(fasciaOrariaRepositoryProvider);
    final result = await repo.save(fascia);
    ref.invalidate(fasceOrarieProvider);
    ref.invalidate(fasceOrarieMedicoProvider(fascia.idMedico));
    ref.invalidate(mediciProvider); // Per rinfrescare
    return result;
  };
});

/// Provider per eliminare una fascia oraria.
final eliminaFasciaOrariaProvider = Provider((ref) {
  return (String id) async {
    final repo = ref.read(fasciaOrariaRepositoryProvider);
    final result = await repo.delete(id);
    ref.invalidate(fasceOrarieProvider);
    return result;
  };
});

/// Provider per ottenere le fasce orarie di un medico specifico.
final fasceOrarieMedicoProvider =
    FutureProvider.family<List<FasciaOraria>, String>((ref, medicoId) async {
  ref.watch(datiVersionProvider);
  final repo = ref.watch(fasciaOrariaRepositoryProvider);
  return repo.getByMedicoId(medicoId);
});

/// Provider che mappa fasciaOrariaId -> FasciaOraria.
/// Utile per recuperare struttura/indirizzo di un appuntamento in O(1).
final fasciaByIdProvider = Provider<Map<String, FasciaOraria>>((ref) {
  final fasceAsync = ref.watch(fasceOrarieProvider);
  final fasce = fasceAsync.valueOrNull ?? const <FasciaOraria>[];
  return {
    for (final f in fasce)
      if (f.id != null) f.id!: f,
  };
});

/// Mappa memoizzata medicoId -> Area della fascia principale (nr=0).
/// Utile per filtri e visualizzazione.
final areaPerMedicoMapProvider = Provider<Map<String, Area>>((ref) {
  final fasceAsync = ref.watch(fasceOrarieProvider);
  final fasce = fasceAsync.valueOrNull ?? const <FasciaOraria>[];
  final areaById = ref.watch(areaByIdProvider);
  return {
    for (final f in fasce)
      if (f.nr == 0 && f.idArea != null)
        f.idMedico: areaById[f.idArea!] ?? const Area(id: '', nome: ''),
  };
});

/// Mappa memoizzata medicoId -> zonaId della fascia principale (nr=0).
final zonaPerMedicoProvider = Provider<Map<String, String>>((ref) {
  final fasceAsync = ref.watch(fasceOrarieProvider);
  final fasce = fasceAsync.valueOrNull ?? const <FasciaOraria>[];
  return {
    for (final f in fasce)
      if (f.nr == 0) f.idMedico: f.zonaId,
  };
});

/// Mappa memoizzata medicoId -> FasciaOraria principale (nr=0).
final fasciaPrincipaleProvider = Provider<Map<String, FasciaOraria>>((ref) {
  final fasceAsync = ref.watch(fasceOrarieProvider);
  final fasce = fasceAsync.valueOrNull ?? const <FasciaOraria>[];
  return {
    for (final f in fasce)
      if (f.nr == 0) f.idMedico: f,
  };
});

/// Mappa memoizzata medicoId -> Distretto della fascia principale (nr=0).
final distrettoPerMedicoProvider = Provider<Map<String, Distretto>>((ref) {
  final fasceAsync = ref.watch(fasceOrarieProvider);
  final fasce = fasceAsync.valueOrNull ?? const <FasciaOraria>[];
  final distrettoByCodice = ref.watch(distrettoByCodiceProvider);
  return {
    for (final f in fasce)
      if (f.nr == 0)
        f.idMedico: distrettoByCodice[f.distrettoId] ?? const Distretto(
          codice: 0,
          nrDistretto: 0,
          nome: 'Sconosciuto',
          codiceAsl: 0,
        ),
  };
});

/// Provider derivato: medici filtrati per le zone selezionate.
/// Filtriamo in base alla zona della fascia principale (nr=0) del medico.
final mediciFiltratiProvider = Provider<AsyncValue<List<Medico>>>((ref) {
  final zoneSelezionate = ref.watch(zoneSelezionateProvider);
  final mediciAsync = ref.watch(mediciProvider);
  final zonaPerMedico = ref.watch(zonaPerMedicoProvider);

  return mediciAsync.when(
    data: (medici) {
      if (zoneSelezionate.isEmpty) return AsyncData(medici);
      final filtrati = medici
          .where((m) => zoneSelezionate.contains(zonaPerMedico[m.id]))
          .toList();
      return AsyncData(filtrati);
    },
    loading: () => const AsyncValue.loading(),
    error: (err, stack) => AsyncValue.error(err, stack),
  );
});

/// Provider per ottenere il provider dell'area di un medico specifico.
final areaPerMedicoProvider = Provider.family<Area?, String>((ref, medicoId) {
  final areaPerMedicoMap = ref.watch(areaPerMedicoMapProvider);
  return areaPerMedicoMap[medicoId];
});