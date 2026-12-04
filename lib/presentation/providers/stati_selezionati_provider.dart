import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';

/// Stati dell'appuntamento selezionati come filtro: condiviso da Pianifica e
/// Gestisci (come gli altri filtri di `TripleFilterRow`).
///
/// Set vuoto = nessun filtro esplicito, e ogni schermata mantiene il proprio
/// comportamento predefinito: Pianifica mostra solo gli appuntamenti non
/// conclusi, Gestisci mostra tutto quel che passa il filtro intervallo date.
/// Con almeno uno stato selezionato si mostrano *solo* quelli, in entrambe,
/// compresi fatto/annullato che altrimenti resterebbero nascosti in Pianifica.
final statiSelezionatiProvider =
    StateNotifierProvider<StatiSelezionatiNotifier, Set<StatoCalendario>>((ref) {
  return StatiSelezionatiNotifier();
});

class StatiSelezionatiNotifier extends StateNotifier<Set<StatoCalendario>> {
  StatiSelezionatiNotifier() : super({});

  void toggle(StatoCalendario stato) {
    if (state.contains(stato)) {
      state = {...state}..remove(stato);
    } else {
      state = {...state, stato};
    }
  }

  void replaceAll(Set<StatoCalendario> nuovi) => state = {...nuovi};

  void clearAll() => state = {};
}
