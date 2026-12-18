import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/data/repositories/calendario_repository.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_calendario_repository.dart';
import 'package:informatoreMS20/domain/scheduler/calendar_scheduler.dart';
import 'package:informatoreMS20/presentation/providers/preferenze_provider.dart'
    show maxMediciPerGiornoProvider;
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';
import 'package:informatoreMS20/presentation/providers/periodi_non_lavorativi_provider.dart'
    show periodiNonLavorativiProvider, calcolaGiorniNonLavorativi;
import 'package:informatoreMS20/presentation/providers/filtri_pianifica_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart'
    show distrettoProvider;

// Import del provider medici
import 'package:informatoreMS20/presentation/providers/medici_provider.dart'
    show mediciProvider, mediciAttiviProvider, fasceOrarieProvider;

// La definizione di maxMediciPerGiornoProvider vive nel file delle preferenze
// (il valore è persistito per utente); qui è riesportata per i chiamanti che
// la importavano da questo file.
export 'package:informatoreMS20/presentation/providers/preferenze_provider.dart'
    show maxMediciPerGiornoProvider;

/// Provider per forzare il refresh del calendario
final refreshTriggerProvider = StateProvider<int>((ref) => 0);

/// Repository calendario.
final calendarioRepositoryProvider = Provider<CalendarioRepository>((ref) {
  return SupabaseCalendarioRepository(
      ref.watch(tableStoreProvider('calendario_appuntamenti')));
}, dependencies: []);

/// Provider per l'intervallo di generazione del calendario.
final calendarioRangeProvider =
    StateNotifierProvider<CalendarioRangeNotifier, (DateTime start, DateTime end)>(
  (ref) => CalendarioRangeNotifier(),
);

/// Provider per il numero massimo di medici per giorno.
///
/// La definizione vive in `preferenze_provider.dart` perché il valore è
/// persistito per utente; qui è solo riesportata (vedi in cima al file).

class CalendarioRangeNotifier extends StateNotifier<(DateTime start, DateTime end)> {
  CalendarioRangeNotifier()
      : super((
          DateTime.now(),
          DateTime.now().add(const Duration(days: 90)),
        ));

  void setRange(DateTime start, DateTime end) => state = (start, end);

  void setStartDate(DateTime start) {
    final currentState = state;
    state = (start, currentState.$2);
  }

  void setWeeks(int settimane) {
    final currentState = state;
    state = (currentState.$1, currentState.$1.add(Duration(days: settimane * 7)));
  }
}

/// Provider che genera il calendario basato su medici filtrati,
/// range e appuntamenti esistenti nel calendario.
final calendarioProvider = FutureProvider<List<CalendarioAppuntamento>>((ref) async {
  // Watch refreshTrigger to force re-fetch after save operations
  ref.watch(refreshTriggerProvider);
  // Rete di sicurezza: si rigenera quando qualunque tabella viene rinfrescata
  // (flush della coda, realtime, invalidazione).
  ref.watch(datiVersionProvider);

  final medici = await ref.watch(mediciAttiviProvider.future);
  // Un medico disattivato non si propone: la sua proposta non nasce proprio.
  // Gli appuntamenti già in tabella (anche suoi) restano nella lista: sono
  // righe, non proposte, e la storia non si nasconde.
  // Filtri di Pianifica (Distretto / Zona / Area): non sono un filtro di
  // vista ma un vincolo sulla GENERAZIONE. Cambiarli fa rigenerare il
  // calendario e i posti di `maxMediciPerGiorno` si distribuiscono solo tra i
  // medici che passano. Gli appuntamenti già in tabella di medici esclusi
  // restano comunque nella lista: sono righe, non proposte.
  final filtri = ref.watch(statoFiltriPianificaProvider);
  // La ASL non sta sulla fascia: si risolve dal distretto della fascia. I
  // distretti si attendono (non `valueOrNull`): una mappa vuota perché la
  // lettura è ancora in corso escluderebbe tutti i medici, e la proposta non
  // nascerebbe affatto. Si legge solo quando c'è un filtro ASL attivo.
  final distrettoByCodice = filtri.asl.isEmpty
      ? const <int, Distretto>{}
      : {
          for (final d in await ref.watch(distrettoProvider.future))
            d.codice: d,
        };
  final range = ref.watch(calendarioRangeProvider);
  final calendarioRepo = ref.watch(calendarioRepositoryProvider);

  // Riusa il caricamento fasce dal provider: una sola lettura condivisa con
  // le altre schermate. `await ...future` è obbligatorio: con `valueOrNull`
  // una lista vuota in caricamento farebbe girare lo scheduler su zero fasce,
  // producendo un calendario vuoto senza alcun errore.
  final allFasce = await ref.watch(fasceOrarieProvider.future);

  // Giorni di stop per tutti (ferie, festivi, chiusure): lo scheduler non ci
  // mette proposte. `await` come per le fasce: una lista vuota perché ancora
  // in caricamento falseerebbe la pianificazione senza dirlo.
  final periodiStop = await ref.watch(periodiNonLavorativiProvider.future);
  final giorniNonLavorativi = calcolaGiorniNonLavorativi(periodiStop);

  // Fascia principale (nr=0) di ogni medico: è la "sede" usata da tutti i
  // filtri Distretto/Zona/Area.
  final fasciaPrincipalePerMedico = <String, FasciaOraria>{
    for (final fascia in allFasce.where((f) => f.nr == 0))
      fascia.idMedico: fascia,
  };

  // Filtra i medici che passano i filtri di Pianifica prima dello scheduler.
  // Con le selezioni vuote non si esclude nessuno.
  final mediciFiltrati = medici
      .where((m) => passaFiltriMedico(
            m,
            filtri,
            fasciaPrincipalePerMedico,
            distrettoByCodice: distrettoByCodice,
          ))
      .toList();

  // Nessun medico da pianificare: il calendario resta comunque una lista
  // (quella degli appuntamenti esistenti), da cui la schermata toglierà i
  // proposti. Restituire `[]` qui farebbe sparire anche i concordati già
  // salvati, che invece vanno mostrati.
  if (mediciFiltrati.isEmpty) {
    final esistentiSenzaGenerazione = await calendarioRepo.getAll();
    return esistentiSenzaGenerazione;
  }

  final esistenti = await calendarioRepo.getAll();

  final maxMedici = ref.watch(maxMediciPerGiornoProvider);
  final scheduler = CalendarScheduler();
  final generati = scheduler.genera(
    medici: mediciFiltrati,
    rangeStart: range.$1,
    rangeEnd: range.$2,
    esistenti: esistenti,
    maxMediciPerGiorno: maxMedici,
    fasceOrarie: allFasce,
    giorniNonLavorativi: giorniNonLavorativi,
    // Anche la singola fascia deve rientrare nei filtri, non solo il medico:
    // un medico può avere fasce in distretti diversi (es. nr=0 nel 12 e nr=1
    // nel 27). Filtrando solo per medico, lo scheduler avrebbe potuto proporre
    // lo slot sulla fascia del 27 e la card avrebbe mostrato quell'indirizzo
    // (e la finestra di dettaglio quella fascia) pur avendo filtrato il 12.
    fasciaAmmessa: filtri.vuoto
        ? null
        : (fascia) => fasciaPassaFiltri(
              fascia,
              filtri,
              distrettoByCodice: distrettoByCodice,
            ),
  );

  // Merge: righe di tabella e proposte dello scheduler.
  //
  // Regola, per coppia (medico, giorno):
  // - le righe in tabella (tutto tranne `proposto`) entrano SEMPRE e tutte;
  // - una proposta generata entra solo se quel giorno non ha già una riga in
  //   tabella e non ha già un'altra proposta.
  //
  // La regola precedente era "una sola riga per chiave, con la priorità dello
  // stato": sembrava deduplicare, ma le righe **identiche** in tabella (un
  // doppio inserimento, es. doppio tap sul salvataggio) hanno la stessa
  // priorità, quindi la prima vinceva, la seconda veniva scartata e la vista
  // ne mostrava una sola. Appena la lista veniva ricalcolata — al primo cambio
  // dei filtri, che rigenera `calendarioProvider` — le due righe ricomparivano
  // entrambe. Non si nasconde un doppio inserimento: due righe in tabella sono
  // due appuntamenti, e vanno visti (e cancellati) tutti e due.
  final perGiorno = <String, List<CalendarioAppuntamento>>{};
  String chiaveGiorno(CalendarioAppuntamento a) =>
      '${a.medicoId}:${a.soloData.year}-${a.soloData.month}-${a.soloData.day}';

  for (final app in esistenti) {
    if (app.stato == StatoCalendario.proposto) continue;
    (perGiorno[chiaveGiorno(app)] ??= []).add(app);
  }

  for (final g in generati) {
    final key = chiaveGiorno(g);
    if (!perGiorno.containsKey(key)) {
      perGiorno[key] = [g];
    }
    // Altrimenti quel medico ha già una riga in tabella (o una proposta) in
    // quel giorno: la proposta generata non si aggiunge.
  }

  return [for (final righe in perGiorno.values) ...righe];
});

/// Provider per salvare un appuntamento nel calendario.
///
/// Prima di scrivere controlla se la riga esiste già in tabella. Serve per i
/// **proposti**: lo scheduler li genera in memoria, quindi hanno un id che in
/// tabella non c'è. Un `upsert` va bene lo stesso (inserisce la riga nuova), ma
/// un `update` su quell'id non troverebbe nulla: in PostgreSQL un UPDATE che
/// non tocca righe non è un errore, quindi la mutazione risulterebbe riuscita e
/// la modifica sparirebbe in silenzio. Un `upsert` invece va sempre bene.
final salvaAppuntamentoProvider = Provider((ref) {
  return (CalendarioAppuntamento appuntamento) async {
    final repo = ref.read(calendarioRepositoryProvider);

    final esistenti = await repo.getAll();
    final inTabella = esistenti.any((a) => a.id == appuntamento.id);

    // Un medico disattivato non può ricevere un appuntamento NUOVO. Agli
    // appuntamenti già in tabella (storia da chiudere o correggere) resta
    // consentito il salvataggio: si nasconde il medico, non la storia.
    if (!inTabella) {
      final medici = await ref.read(mediciProvider.future);
      final medico =
          medici.where((m) => m.id == appuntamento.medicoId).firstOrNull;
      if (medico != null && medico.disattivato) {
        throw RejectedWriteException(
          'Il medico ${medico.nomeCompleto} è disattivato: non è possibile '
          'aggiungere un nuovo appuntamento. Riattivalo dalla scheda Medici.',
          0,
          '',
        );
      }
    }

    final result = inTabella
        ? await repo.update(appuntamento)
        : await repo.save(appuntamento);

    // Forza refresh incrementando il trigger
    ref.read(refreshTriggerProvider.notifier).update((v) => v + 1);
    return result;
  };
});

/// Provider per confermare un appuntamento (cambia stato da proposto a confermato).
final confermaAppuntamentoProvider = Provider((ref) {
  return (String id) async {
    final repo = ref.read(calendarioRepositoryProvider);
    final result = await repo.updateStato(id, StatoCalendario.confermato);
    ref.invalidate(calendarioProvider);
    return result;
  };
});

/// Provider che mappa medicoId -> Medico.
final medicoByIdProvider = Provider<Map<String, Medico>>((ref) {
  final async = ref.watch(mediciProvider);
  return {
    for (final m in (async.valueOrNull ?? [])) m.id: m,
  };
});

/// Provider family: storico degli appuntamenti di un medico specifico.
///
/// Comprende **tutte** le righe salvate del medico, da sempre a sempre e
/// anche con data futura, dal più recente al più vecchio (lo stesso verso
/// dello Storico). I proposti restano fuori: sono generati in memoria dallo
/// scheduler e non esistono in tabella, quindi non fanno parte del
/// calendario salvato.
final appuntamentiPerMedicoProvider = Provider.autoDispose
    .family<List<CalendarioAppuntamento>, String>((ref, medicoId) {
  final calendarioAsync = ref.watch(calendarioProvider);
  return calendarioAsync.when(
    data: (lista) => lista
        .where(
          (a) =>
              a.medicoId == medicoId &&
              a.stato != StatoCalendario.proposto,
        )
        .toList()
      ..sort((a, b) => b.data.compareTo(a.data)),
    loading: () => <CalendarioAppuntamento>[],
    error: (_, __) => <CalendarioAppuntamento>[],
  );
});

/// Calcola la prossima visita di un singolo medico, una volta per build.
/// Usato dai tile della lista medici (cache automatico per medicoId).
/// Implementazione O(1) per medico grazie a `appuntamentiPerMedicoMapProvider`.
final prossimaVisitaPerMedicoProvider =
    Provider.family<DateTime?, String>((ref, medicoId) {
  ref.watch(calendarioProvider);
  final mediciAsync = ref.watch(mediciProvider);
  final medici = mediciAsync.valueOrNull ?? const <Medico>[];
  final appuntamentiMap = ref.watch(appuntamentiPerMedicoMapProvider);

  // Lookup O(n) solo per trovare l'oggetto Medico (serve la periodicitaGiorni).
  // N=204 → trascurabile.
  for (final m in medici) {
    if (m.id == medicoId) {
      return _calcolaProssimaVisita(m, appuntamentiMap);
    }
  }
  return null;
});

/// Raggruppa TUTTI gli appuntamenti per medicoId in una singola passata.
/// Complessità: O(calendario_size) per build della mappa, O(1) per ogni
/// lookup successivo. Fondamentale: senza questa mappa, calcolare la
/// prossima visita per 204 medici era O(calendario_size × 204), che con
/// migliaia di appuntamenti bloccava la UI per secondi durante il build.
final appuntamentiPerMedicoMapProvider =
    Provider<Map<String, List<CalendarioAppuntamento>>>((ref) {
  final calendario = ref.watch(calendarioProvider).valueOrNull ?? const <CalendarioAppuntamento>[];
  final result = <String, List<CalendarioAppuntamento>>{};
  for (final app in calendario) {
    (result[app.medicoId] ??= <CalendarioAppuntamento>[]).add(app);
  }
  return result;
});

/// Mappa memoizzata medicoId -> prossima visita per TUTTI i medici.
/// Calcolata una sola volta per render, evita N passate sul calendario
/// durante l'ordinamento e il rendering di molti tile.
final prossimeVisiteProvider = Provider<Map<String, DateTime?>>((ref) {
  // Dipendenze: cambia calendario o lista medici → ricalcola.
  ref.watch(calendarioProvider);
  final medici = ref.watch(mediciProvider).valueOrNull ?? const <Medico>[];
  final appuntamentiMap = ref.watch(appuntamentiPerMedicoMapProvider);
  return {
    for (final m in medici) m.id: _calcolaProssimaVisita(m, appuntamentiMap),
  };
});

/// Mappa memoizzata medicoId -> **ultima visita effettuata** (stato `fatto`).
///
/// Distinta dalla prossima: quella può essere una data prevista (concordato,
/// confermato o `ultimo fatto` + periodicità), questa è solo una visita
/// realmente registrata come fatta. Nella lista Medici stanno affiancate.
final ultimeVisiteProvider = Provider<Map<String, DateTime?>>((ref) {
  ref.watch(calendarioProvider);
  final medici = ref.watch(mediciProvider).valueOrNull ?? const <Medico>[];
  final appuntamentiMap = ref.watch(appuntamentiPerMedicoMapProvider);
  return {
    for (final m in medici) m.id: _calcolaUltimaVisita(appuntamentiMap[m.id]),
  };
});

/// Ultima visita effettuata: la più recente con stato `fatto` che non sia nel
/// futuro (una data già registrata come fatta in avanti è un dato incoerente;
/// si preferisce comunque la passata più vicina a oggi).
DateTime? _calcolaUltimaVisita(List<CalendarioAppuntamento>? apps) {
  if (apps == null || apps.isEmpty) return null;
  final oggi = DateTime.now().dateOnly;
  DateTime? ultima;
  for (final a in apps) {
    if (a.stato != StatoCalendario.fatto) continue;
    if (a.soloData.isAfter(oggi)) continue;
    if (ultima == null || a.soloData.isAfter(ultima)) ultima = a.soloData;
  }
  return ultima;
}

/// Calcola la prossima visita confermata/concordata di un medico.
///
/// Data **solo** da un accordo preso: il primo appuntamento futuro con stato
/// `concordato` o `confermato`. Proposti e stime (ultimo fatto +
/// periodicità) NON contano: quella casella resta vuota finché non c'è un
/// appuntamento fissato. L'ultima visita effettuata è separata,
/// [ultimeVisiteProvider].
///
/// Costo: O(1) per il lookup della lista + O(k) per la scansione della
/// sottolista del singolo medico.
DateTime? _calcolaProssimaVisita(
  Medico medico,
  Map<String, List<CalendarioAppuntamento>> appuntamentiMap,
) {
  final apps = appuntamentiMap[medico.id] ?? const <CalendarioAppuntamento>[];
  if (apps.isEmpty) return null;

  final oggi = DateTime.now().dateOnly;
  DateTime? prossima;

  for (final app in apps) {
    // Solo fissati (concordato/confermato) e solo da oggi in avanti.
    if (app.stato != StatoCalendario.concordato &&
        app.stato != StatoCalendario.confermato) {
      continue;
    }
    final data = app.soloData;
    if (data.isBefore(oggi)) continue;
    if (prossima == null || data.isBefore(prossima)) prossima = data;
  }

  return prossima;
}

/// Provider family per gli appuntamenti di una specifica data.
final appuntamentiDelGiornoProvider = Provider.autoDispose
    .family<List<CalendarioAppuntamento>, DateTime>((ref, data) {
  final calendarioAsync = ref.watch(calendarioProvider);
  return calendarioAsync.when(
    data: (lista) {
      final giorno = DateTime(data.year, data.month, data.day);
      return lista.where((a) => a.soloData.isAtSameMomentAs(giorno)).toList()
        ..sort((a, b) => a.data.compareTo(b.data));
    },
    loading: () => [],
    error: (_, __) => [],
  );
});

/// Modello per i contatori appuntamenti di un giorno.
class ContatoriGiorno {
  final int proposti;
  final int confermati;
  final int concordati;

  const ContatoriGiorno({
    this.proposti = 0,
    this.confermati = 0,
    this.concordati = 0,
  });

  int get totaleConfermati => confermati + concordati;

  ContatoriGiorno copyWith({int? proposti, int? confermati, int? concordati}) {
    return ContatoriGiorno(
      proposti: proposti ?? this.proposti,
      confermati: confermati ?? this.confermati,
      concordati: concordati ?? this.concordati,
    );
  }
}

/// Provider per contare gli appuntamenti per giorno nel mese visualizzato.
final contatoriPerMeseProvider = Provider<Map<DateTime, ContatoriGiorno>>((ref) {
  final calendarioAsync = ref.watch(calendarioProvider);
  final Map<DateTime, ContatoriGiorno> contatori = {};

  calendarioAsync.when(
    data: (lista) {
      for (final app in lista) {
        final key = DateTime(app.soloData.year, app.soloData.month, app.soloData.day);
        final corrente = contatori[key] ?? const ContatoriGiorno();

        final nuovo = switch (app.stato) {
          StatoCalendario.proposto => corrente.copyWith(proposti: corrente.proposti + 1),
          StatoCalendario.confermato => corrente.copyWith(confermati: corrente.confermati + 1),
          StatoCalendario.concordato => corrente.copyWith(concordati: corrente.concordati + 1),
          StatoCalendario.fatto || StatoCalendario.annullato => corrente,
        };
        contatori[key] = nuovo;
      }
    },
    loading: () {},
    error: (_, __) {},
  );

  return contatori;
});

/// Provider family per i contatori di un giorno specifico.
final contatoreDelGiornoProvider = Provider.autoDispose
    .family<ContatoriGiorno, DateTime>((ref, data) {
  final contatori = ref.watch(contatoriPerMeseProvider);
  final key = DateTime(data.year, data.month, data.day);
  return contatori[key] ?? const ContatoriGiorno();
});

/// Ripartizione settimanale degli appuntamenti del mese visualizzato.
///
/// Le settimane sono quelle del calendario (lunedì → domenica), le stesse
/// righe che disegna `TableCalendar`. Conta solo gli appuntamenti in tabella
/// (`totaleConfermati`), gli stessi che il Calendario mostra.
class RipartizioneSettimanale {
  /// Totale degli appuntamenti del mese (la somma delle settimane).
  final int totale;

  /// Appuntamenti per settimana, dalla prima all'ultima del mese.
  final List<int> settimane;

  const RipartizioneSettimanale({required this.totale, required this.settimane});

  /// Es. `24 visite nel mese, settimanali 5+5+5+4+1`.
  String get descrizione {
    final ripartizione = settimane.join('+');
    return '$totale ${totale == 1 ? 'visita' : 'visite'} nel mese, '
        'settimanali $ripartizione';
  }
}

/// Calcola la [RipartizioneSettimanale] per il mese di [mese].
final ripartizioneSettimanaleProvider =
    Provider.family<RipartizioneSettimanale, DateTime>((ref, mese) {
  final contatori = ref.watch(contatoriPerMeseProvider);

  final primo = DateTime(mese.year, mese.month, 1);

  final ultimo = DateTime(primo.year, primo.month + 1, 0); // ultimo del mese
  // Le settimane sono quelle del calendario (lunedì → domenica), come le
  // righe che il TableCalendar disegna. Il primo giorno del mese può cadere
  // a metà settimana: la prima settimana parte dal lunedì precedente, e i
  // giorni che cadono nel mese prima non contano. Così il numero di settimane
  // e il modo di raggruppare i giorni coincidono con quello che si vede.
  var lunedi = primo.subtract(Duration(days: primo.weekday - DateTime.monday));
  final settimane = <int>[];
  var totale = 0;
  while (lunedi.isBefore(ultimo) || lunedi.isAtSameMomentAs(ultimo)) {
    var sommaSettimana = 0;
    for (var i = 0; i < 7; i++) {
      final giorno = lunedi.add(Duration(days: i));
      // Solo i giorni di questo mese: quelli a cavallo (fine del mese prima,
      // inizio del mese dopo) appartengono ad altre ripartizioni.
      if (giorno.month != primo.month || giorno.year != primo.year) continue;
      sommaSettimana += contatori[giorno]?.totaleConfermati ?? 0;
    }
    settimane.add(sommaSettimana);
    totale += sommaSettimana;
    lunedi = lunedi.add(const Duration(days: 7));
  }

  return RipartizioneSettimanale(totale: totale, settimane: settimane);
});

/// Provider per eliminare un appuntamento dal calendario.
final eliminaAppuntamentoProvider = Provider((ref) {
  return (String id) async {
    final repo = ref.read(calendarioRepositoryProvider);
    final result = await repo.delete(id);
    ref.invalidate(calendarioProvider);
    return result;
  };
});
