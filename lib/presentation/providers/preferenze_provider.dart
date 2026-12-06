import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/data/preferences/preferenze_store.dart';
import 'package:informatoreMS20/presentation/providers/utente_provider.dart';

/// Valore di partenza dei medici per giorno: lo stesso che aveva il vecchio
/// `StateProvider` prima che la preferenza venisse salvata.
const int mediciPerGiornoPredefinito = 8;

/// Numero massimo di medici visitabili in un giorno (scheduler).
///
/// È una preferenza **persistita**: viene salvata in `SharedPreferences` con
/// chiave `<utente>:mediciPerGiorno`, quindi resta dopo il riavvio ed è
/// separata per utente. In futuro, quando servirà condividerla tra dispositivi,
/// basta sostituire [PreferenzeStore] con un'implementazione su una tabella
/// `configurazioni` Supabase: i chiamanti non cambiano.
final maxMediciPerGiornoProvider =
    StateNotifierProvider<MaxMediciPerGiornoNotifier, int>((ref) {
  return MaxMediciPerGiornoNotifier(
    ref.watch(preferenzeStoreProvider),
    ref.watch(utenteCorrenteProvider),
  );
});

class MaxMediciPerGiornoNotifier extends StateNotifier<int> {
  MaxMediciPerGiornoNotifier(this._store, this._utente)
      : super(_letto(_store, _utente));

  final PreferenzeStore _store;
  final String _utente;

  static String _chiave(String utente) => '$utente:mediciPerGiorno';

  static int _letto(PreferenzeStore store, String utente) {
    final salvato = int.tryParse(store.leggi(_chiave(utente)) ?? '');
    return (salvato != null && salvato > 0)
        ? salvato
        : mediciPerGiornoPredefinito;
  }

  /// Salva il nuovo valore e lo applica subito allo scheduler.
  void imposta(int valore) {
    if (valore <= 0) return;
    state = valore;
    _store.scrivi(_chiave(_utente), '$valore');
  }
}
