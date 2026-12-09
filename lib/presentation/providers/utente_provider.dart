import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/data/preferences/preferenze_store.dart';

/// Utente predefinito del campo "Utente" nella schermata di accesso.
///
/// È un utente **finto e fisso** (un indirizzo email): non è un'identità
/// autenticata, serve solo come chiave delle preferenze. Il campo resta
/// modificabile, ma chi non lo tocca parte sempre da qui.
const String utentePredefinito = 'franco.savarese@libero.it';

const String _chiaveUtente = 'utente';

/// Nome utente corrente, usato come chiave di tutte le preferenze.
///
/// Il login resta quello di sempre (password del giorno + sessione anonima
/// Supabase): questa stringa non è un'autenticazione, è un'etichetta con cui
/// si separano le preferenze (es. medici per giorno) tra utenti diversi sullo
/// stesso dispositivo. L'ultimo nome usato viene ricordato.
final utenteCorrenteProvider =
    StateNotifierProvider<UtenteCorrenteNotifier, String>((ref) {
  return UtenteCorrenteNotifier(ref.watch(preferenzeStoreProvider));
});

class UtenteCorrenteNotifier extends StateNotifier<String> {
  UtenteCorrenteNotifier(this._store) : super(_letto(_store));

  final PreferenzeStore _store;

  static String _letto(PreferenzeStore store) {
    final salvato = store.leggi(_chiaveUtente)?.trim() ?? '';
    return salvato.isEmpty ? utentePredefinito : salvato;
  }

  /// Imposta il nome utente corrente e lo ricorda per il prossimo accesso.
  /// Un campo vuoto ricade sul predefinito: la chiave delle preferenze non
  /// deve mai essere una stringa vuota.
  void imposta(String utente) {
    final pulito = utente.trim();
    final valore = pulito.isEmpty ? utentePredefinito : pulito;
    state = valore;
    _store.scrivi(_chiaveUtente, valore);
  }
}
