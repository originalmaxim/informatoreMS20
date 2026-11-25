import 'package:informatoreMS20/data/local/mutation.dart';

/// Restituisce la vista dell'app: istantanea del server + coda applicata sopra.
/// L'ordine della coda è quello di inserimento: l'ultima operazione vince.
///
/// Funzione pura: nessuna rete, nessun database. È il cuore della "query
/// locale": non esistono righe ottimistiche nel database locale, quindi non
/// c'è niente da disfare quando un invio fallisce.
List<Map<String, dynamic>> applyMutations({
  required String table,
  required String pkCol,
  required List<Map<String, dynamic>> snapshot,
  required List<Mutation> mutazioni,
}) {
  // copia superficiale delle righe: non modifichiamo quelle in cache
  final righe = <String, Map<String, dynamic>>{};
  final ordine = <String>[];
  for (final r in snapshot) {
    final key = r[pkCol].toString();
    righe[key] = Map<String, dynamic>.from(r);
    ordine.add(key);
  }

  for (final m in mutazioni) {
    if (m.table != table) continue;
    switch (m.tipo) {
      case TipoMutazione.upsert:
        final key = m.payload[pkCol].toString();
        if (!righe.containsKey(key)) ordine.add(key);
        righe[key] = Map<String, dynamic>.from(m.payload);
      case TipoMutazione.update:
        final key = m.rigaPk!;
        final esistente = righe[key];
        if (esistente == null) {
          // La riga non era nell'istantanea (creata su un altro device):
          // si applica comunque; i campi mancanti arriveranno col refetch.
          righe[key] = {...m.payload, pkCol: key};
          ordine.add(key);
        } else {
          righe[key] = {...esistente, ...m.payload};
        }
      case TipoMutazione.delete:
        righe.remove(m.rigaPk!);
        ordine.remove(m.rigaPk!);
      case TipoMutazione.deleteWhere:
        final chiavi = righe.entries
            .where((e) => e.value[m.filtroCol]?.toString() == m.filtroVal)
            .map((e) => e.key)
            .toList();
        for (final k in chiavi) {
          righe.remove(k);
          ordine.remove(k);
        }
    }
  }

  return [for (final k in ordine) righe[k]!];
}