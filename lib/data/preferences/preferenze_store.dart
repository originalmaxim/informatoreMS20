import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistenza delle preferenze dell'app.
///
/// È un'astrazione minima (`leggi`/`scrivi` su stringhe) perché il backend
/// delle preferenze può cambiare senza toccare chi le usa: oggi è
/// `SharedPreferences` (memoria locale del dispositivo/browser), domani può
/// essere una tabella `configurazioni` su Supabase.
///
/// La chiave include sempre il nome utente (vedi `utenteCorrenteProvider`):
/// cambiando utente le preferenze sono un insieme separato, anche sullo
/// stesso dispositivo.
abstract class PreferenzeStore {
  String? leggi(String chiave);
  Future<void> scrivi(String chiave, String valore);
}

/// Implementazione in memoria: default quando non c'è `SharedPreferences`
/// (test, avvii parziali). Le preferenze non sopravvivono al riavvio, ma
/// nulla esplode: è solo un ripiego.
class PreferenzeMemoria implements PreferenzeStore {
  final Map<String, String> _valori = <String, String>{};

  @override
  String? leggi(String chiave) => _valori[chiave];

  @override
  Future<void> scrivi(String chiave, String valore) async {
    _valori[chiave] = valore;
  }
}

/// Implementazione reale: `SharedPreferences` (shared_preferences).
class PreferenzeSharedPreferences implements PreferenzeStore {
  PreferenzeSharedPreferences(this._prefs);

  final SharedPreferences _prefs;

  @override
  String? leggi(String chiave) => _prefs.getString(chiave);

  @override
  Future<void> scrivi(String chiave, String valore) =>
      _prefs.setString(chiave, valore);
}

/// Store delle preferenze. In `main` è sovrascritto con la versione su
/// `SharedPreferences`; senza override resta quello in memoria (test).
final preferenzeStoreProvider = Provider<PreferenzeStore>(
  (ref) => PreferenzeMemoria(),
);
