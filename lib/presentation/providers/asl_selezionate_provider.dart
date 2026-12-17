import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Stato del filtro ASL condiviso (Gestisci): set di codici ASL selezionati.
///
/// Vuoto = nessun filtro. Pianifica e Storico hanno i propri (vedi
/// `filtri_pianifica_provider.dart` e `filtri_storico_provider.dart`): una
/// selezione fatta in una schermata non deve svuotare le altre.
final aslSelezionateProvider =
    StateNotifierProvider<AslSelezionateNotifier, Set<int>>((ref) {
  return AslSelezionateNotifier();
});

class AslSelezionateNotifier extends StateNotifier<Set<int>> {
  AslSelezionateNotifier() : super({});

  void toggle(int codice) {
    if (state.contains(codice)) {
      state = {...state}..remove(codice);
    } else {
      state = {...state, codice};
    }
  }

  void replaceAll(Set<int> nuovi) => state = {...nuovi};

  void clearAll() => state = {};
}
