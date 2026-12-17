import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart'
    show AreeSelezionateNotifier;
import 'package:informatoreMS20/presentation/providers/asl_selezionate_provider.dart'
    show AslSelezionateNotifier;
import 'package:informatoreMS20/presentation/providers/distretti_selezionati_provider.dart'
    show DistrettiSelezionatiNotifier;
import 'package:informatoreMS20/presentation/providers/zone_selezionate_provider.dart'
    show ZoneSelezionateNotifier;

/// Filtri ASL / Distretto / Zona / Area attivi. Vuoto = nessun filtro.
class StatoFiltri {
  const StatoFiltri({
    required this.asl,
    required this.distretti,
    required this.zone,
    required this.aree,
  });

  final Set<int> asl;
  final Set<int> distretti;
  final Set<String> zone;
  final Set<String> aree;

  bool get vuoto =>
      asl.isEmpty && distretti.isEmpty && zone.isEmpty && aree.isEmpty;
}

/// true se [fascia] rientra nei filtri ASL / Distretto / Zona / Area impostati.
///
/// Le condizioni si sommano (AND): con due selezioni servono entrambe. La ASL
/// non è un campo della fascia: si risolve dal suo distretto tramite
/// [distrettoByCodice] (`codice` → distretto, ciascuno con il proprio
/// `codiceAsl`).
bool fasciaPassaFiltri(
  FasciaOraria fascia,
  StatoFiltri filtri, {
  Map<int, Distretto> distrettoByCodice = const {},
}) {
  if (filtri.vuoto) return true;
  if (filtri.asl.isNotEmpty) {
    final distretto = distrettoByCodice[fascia.distrettoId];
    if (distretto == null || !filtri.asl.contains(distretto.codiceAsl)) {
      return false;
    }
  }
  if (filtri.distretti.isNotEmpty &&
      !filtri.distretti.contains(fascia.distrettoId)) {
    return false;
  }
  if (filtri.zone.isNotEmpty && !filtri.zone.contains(fascia.zonaId)) {
    return false;
  }
  if (filtri.aree.isNotEmpty) {
    final idArea = fascia.idArea;
    if (idArea == null || !filtri.aree.contains(idArea)) return false;
  }
  return true;
}

/// true se [medico] passa i filtri ASL / Distretto / Zona / Area.
///
/// Il riferimento è la **fascia principale** del medico (nr = 0), la stessa
/// che usano l'elenco Medici e i filtri di Pianifica: un medico può avere più
/// fasce, ma la sua "sede" è quella principale.
bool passaFiltriMedico(
  Medico medico,
  StatoFiltri filtri,
  Map<String, FasciaOraria> fasciaPrincipalePerMedico, {
  Map<int, Distretto> distrettoByCodice = const {},
}) {
  if (filtri.vuoto) return true;
  final fascia = fasciaPrincipalePerMedico[medico.id];
  // Senza fascia principale il medico non ha una zona/distretto/area di
  // riferimento: non può passare un filtro impostato su quelli.
  if (fascia == null) return false;
  return fasciaPassaFiltri(
    fascia,
    filtri,
    distrettoByCodice: distrettoByCodice,
  );
}

// ────────────────────────────────────────────────────────────────────────────
// Gruppo PIANIFICA
//
// Questi filtri agiscono sulla **generazione**: `calendarioProvider` limita i
// medici passati allo scheduler, quindi i posti di `maxMediciPerGiorno` si
// distribuiscono solo tra i medici selezionati.
//
// Sono provider PROPRI, distinti da quelli di Gestisci (definiti nei file
// `distretti_selezionati_provider`, `zone_selezionate_provider`,
// `area_provider`): prima erano gli stessi e una selezione fatta in Pianifica
// svuotava anche Gestisci, senza che se ne capisse il perché.
// ────────────────────────────────────────────────────────────────────────────

final aslPianificaProvider =
    StateNotifierProvider<AslSelezionateNotifier, Set<int>>((ref) {
  return AslSelezionateNotifier();
});

final distrettiPianificaProvider =
    StateNotifierProvider<DistrettiSelezionatiNotifier, Set<int>>((ref) {
  return DistrettiSelezionatiNotifier();
});

final zonePianificaProvider =
    StateNotifierProvider<ZoneSelezionateNotifier, Set<String>>((ref) {
  return ZoneSelezionateNotifier();
});

final areePianificaProvider =
    StateNotifierProvider<AreeSelezionateNotifier, Set<String>>((ref) {
  return AreeSelezionateNotifier();
});

/// I filtri di Pianifica, nella forma letta da `calendarioProvider` e dalla
/// schermata.
final statoFiltriPianificaProvider = Provider<StatoFiltri>((ref) {
  return StatoFiltri(
    asl: ref.watch(aslPianificaProvider),
    distretti: ref.watch(distrettiPianificaProvider),
    zone: ref.watch(zonePianificaProvider),
    aree: ref.watch(areePianificaProvider),
  );
});
