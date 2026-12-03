import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';

/// Stati dell'appuntamento selezionati come filtro nella schermata Pianifica.
///
/// Set vuoto = nessun filtro esplicito: la schermata mantiene il suo
/// comportamento predefinito (mostra solo gli appuntamenti non conclusi).
/// Con almeno uno stato selezionato si mostrano *solo* quelli, compresi
/// fatto/annullato che altrimenti resterebbero nascosti.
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
