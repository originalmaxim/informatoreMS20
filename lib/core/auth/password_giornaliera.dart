/// Password di accesso all'app, calcolata dalla data del giorno.
///
/// La password non è memorizzata da nessuna parte: si ricalcola da `weekday`,
/// `month` e `year` della data di oggi, quindi vale solo per la giornata e
/// domani è già diversa.
///
/// Formato, tre lettere per giorno e mese:
///
///     gio@dic@2026!
///
/// cioè: giorno della settimana (3 lettere) `@` mese (3 lettere) `@` anno `!`.
/// Il giorno del mese non compare.
///
/// Per il 4 dicembre 2026 (un venerdì) la password è `ven@dic@2026!`.
///
/// Nota: NON è una protezione dei dati. È un filtro su chi apre l'app: la
/// stringa sta nel codice compilato, chiunque abbia il file la può leggere, e
/// l'accesso al backend resta quello anonimo di Supabase (la sicurezza dei dati
/// sta nelle policy RLS, che non cambiano). Serve a non lasciare l'app aperta a
/// chiunque la installi.
library;

/// Password valida per [data].
String passwordDelGiorno(DateTime data) =>
    '${nomeGiorno(data)}$separatore${nomeMese(data)}$separatore'
    '${data.year}$suffisso';

/// true se [proposta] è la password di oggi.
///
/// Il confronto ignora spazi ai bordi e maiuscole/minuscole: la tastiera di un
/// telefono mette la maiuscola da sola sulla prima lettera, e respingere "Ven"
/// quando la password è "ven" sarebbe solo un dispetto. La stringa da
/// indovinare resta la stessa.
bool passwordValida(String proposta, {DateTime? adesso}) {
  final oggi = adesso ?? DateTime.now();
  return proposta.trim().toLowerCase() ==
      passwordDelGiorno(oggi).toLowerCase();
}

/// Separatore tra le parti della password.
const String separatore = '@';

/// Carattere finale obbligatorio.
const String suffisso = '!';

/// Codice del giorno della settimana, tre lettere minuscole: lun, mar, mer,
/// gio, ven, sab, dom.
String nomeGiorno(DateTime data) => switch (data.weekday) {
      DateTime.monday => 'lun',
      DateTime.tuesday => 'mar',
      DateTime.wednesday => 'mer',
      DateTime.thursday => 'gio',
      DateTime.friday => 'ven',
      DateTime.saturday => 'sab',
      DateTime.sunday => 'dom',
      _ => '???',
    };

/// Nome abbreviato del mese, tre lettere minuscole: gen, feb, mar, apr, mag,
/// giu, lug, ago, set, ott, nov, dic.
String nomeMese(DateTime data) {
  const nomi = [
    'gen',
    'feb',
    'mar',
    'apr',
    'mag',
    'giu',
    'lug',
    'ago',
    'set',
    'ott',
    'nov',
    'dic',
  ];
  return nomi[data.month - 1];
}
