import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart'
    show AreeSelezionateNotifier;
import 'package:informatoreMS20/presentation/providers/distretti_selezionati_provider.dart'
    show DistrettiSelezionatiNotifier;
import 'package:informatoreMS20/presentation/providers/stati_selezionati_provider.dart'
    show StatiSelezionatiNotifier;
import 'package:informatoreMS20/presentation/providers/zone_selezionate_provider.dart'
    show ZoneSelezionateNotifier;

// ────────────────────────────────────────────────────────────────────────────
// Filtri dello STORICO
//
// Provider PROPRI, come quelli di Pianifica: una selezione fatta nello storico
// non deve svuotare Gestisci né Pianifica. Lo storico lavora solo sugli
// appuntamenti conclusi, quindi i provider condivisi non sarebbero adatti
// nemmeno come valori di partenza.
// ────────────────────────────────────────────────────────────────────────────

final distrettiStoricoProvider =
    StateNotifierProvider<DistrettiSelezionatiNotifier, Set<int>>((ref) {
  return DistrettiSelezionatiNotifier();
});

final zoneStoricoProvider =
    StateNotifierProvider<ZoneSelezionateNotifier, Set<String>>((ref) {
  return ZoneSelezionateNotifier();
});

/// Non mostrato nella riga dei filtri (lo storico non filtra per area): esiste
/// perché `FiltriProviders` ne richiede uno e lo storico lo passa "vuoto".
final areeStoricoProvider =
    StateNotifierProvider<AreeSelezionateNotifier, Set<String>>((ref) {
  return AreeSelezionateNotifier();
});

/// Stati dello storico: **di default entrambi accesi** (fatto e annullato).
///
/// Qui il set è una lista bianca, non "vuoto = nessun filtro" come in
/// Pianifica: lo storico mostra per definizione solo appuntamenti conclusi, e
/// spegnere una spunta deve toglierli davvero. Con tutte e due spente la lista
/// è vuota, e lo stato vuoto lo dice.
final statiStoricoProvider =
    StateNotifierProvider<StatiSelezionatiNotifier, Set<StatoCalendario>>((ref) {
  return StatiSelezionatiNotifier()
    ..replaceAll({StatoCalendario.fatto, StatoCalendario.annullato});
});
