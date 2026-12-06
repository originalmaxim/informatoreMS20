import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/data/repositories/calendario_repository.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_calendario_repository.dart';
import 'package:informatoreMS20/domain/scheduler/calendar_scheduler.dart';
import 'package:informatoreMS20/presentation/providers/preferenze_provider.dart'
    show maxMediciPerGiornoProvider;
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_selezionate_provider.dart';

// Import del provider medici
import 'package:informatoreMS20/presentation/providers/medici_provider.dart'
    show mediciProvider, fasceOrarieProvider;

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

  final medici = await ref.watch(mediciProvider.future);
  final zoneSelezionate = ref.watch(zoneSelezionateProvider);
  final range = ref.watch(calendarioRangeProvider);
  final calendarioRepo = ref.watch(calendarioRepositoryProvider);

  // Riusa il caricamento fasce dal provider: una sola lettura condivisa con
  // le altre schermate. `await ...future` è obbligatorio: con `valueOrNull`
  // una lista vuota in caricamento farebbe girare lo scheduler su zero fasce,
  // producendo un calendario vuoto senza alcun errore.
  final allFasce = await ref.watch(fasceOrarieProvider.future);

  // Costruisci map medicoId -> zonaId della fascia principale (nr=0)
  final zonaPerMedico = <String, String>{};
  for (final fascia in allFasce.where((f) => f.nr == 0)) {
    zonaPerMedico[fascia.idMedico] = fascia.zonaId;
  }

  // Filtra i medici in base alla zona della loro fascia principale
  final mediciFiltrati = zoneSelezionate.isEmpty
      ? medici
      : medici.where((m) => zoneSelezionate.contains(zonaPerMedico[m.id])).toList();

  if (mediciFiltrati.isEmpty) return [];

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
  );

  // Merge: esistenti hanno precedenza sui generati
  // Mappa medicoId + data per gestire i duplicati
  final medicoPerData = <String, CalendarioAppuntamento>{};

  // Prima aggiungiamo quelli esistenti
  for (final app in esistenti) {
    final key = '${app.medicoId}:${app.soloData.year}-${app.soloData.month}-${app.soloData.day}';
    final prioritaStato = {
      StatoCalendario.fatto: 4,
      StatoCalendario.annullato: 3,
      StatoCalendario.concordato: 2,
      StatoCalendario.confermato: 1,
      StatoCalendario.proposto: 0,
    };
    final esistente = medicoPerData[key];
    if (esistente == null ||
        (prioritaStato[app.stato] ?? 0) > (prioritaStato[esistente.stato] ?? 0)) {
      medicoPerData[key] = app;
    }
  }

  // Poi aggiungiamo i generati solo se non esiste già un appuntamento concordato/confermato per quel giorno
  for (final g in generati) {
    // Non aggiungere se esiste già un appuntamento concordato/confermato per lo stesso medico nello stesso giorno
    final key = '${g.medicoId}:${g.soloData.year}-${g.soloData.month}-${g.soloData.day}';
    final esisteConcordato = medicoPerData.values.any((a) =>
        a.medicoId == g.medicoId &&
        a.soloData.isAtSameMomentAs(g.soloData) &&
        (a.stato == StatoCalendario.concordato || a.stato == StatoCalendario.confermato));

    if (!esisteConcordato && !medicoPerData.containsKey(key)) {
      medicoPerData[key] = g;
    }
  }

  return medicoPerData.values.toList();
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

/// Provider family: appuntamenti calendario per un medico specifico.
final appuntamentiPerMedicoProvider = Provider.autoDispose
    .family<List<CalendarioAppuntamento>, String>((ref, medicoId) {
  final calendarioAsync = ref.watch(calendarioProvider);
  return calendarioAsync.when(
    data: (lista) => lista
        .where((a) => a.medicoId == medicoId)
        .toList()
      ..sort((a, b) => a.data.compareTo(b.data)),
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

/// Calcola la prossima visita di un medico usando la mappa pre-raggruppata.
/// Costo: O(1) per il lookup + O(k log k) per l'ordinamento della
/// sottolista (k = numero appuntamenti del singolo medico, di solito < 10).
DateTime? _calcolaProssimaVisita(
  Medico medico,
  Map<String, List<CalendarioAppuntamento>> appuntamentiMap,
) {
  final apps = appuntamentiMap[medico.id] ?? const <CalendarioAppuntamento>[];
  if (apps.isEmpty) return null;

  // Singola passata per separare concordati/proposti/fatti.
  final concordati = <CalendarioAppuntamento>[];
  final proposti = <CalendarioAppuntamento>[];
  CalendarioAppuntamento? ultimoFatto;
  for (final app in apps) {
    switch (app.stato) {
      case StatoCalendario.concordato:
        concordati.add(app);
      case StatoCalendario.proposto:
        proposti.add(app);
      case StatoCalendario.fatto:
        if (ultimoFatto == null || app.data.isAfter(ultimoFatto.data)) {
          ultimoFatto = app;
        }
      case StatoCalendario.confermato:
      case StatoCalendario.annullato:
        // non rilevanti per la prossima visita
        break;
    }
  }

  if (concordati.isNotEmpty) {
    concordati.sort((a, b) => a.data.compareTo(b.data));
    return concordati.first.soloData;
  }
  if (proposti.isNotEmpty) {
    proposti.sort((a, b) => a.data.compareTo(b.data));
    return proposti.first.soloData;
  }
  if (ultimoFatto != null) {
    return ultimoFatto.soloData.addDays(medico.periodicitaGiorni);
  }
  return null;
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
/// Le settimane sono quelle del calendario (lunedì → domenica): la prima
/// parte dal giorno 1 del mese e le successive ogni 7 giorni, anche quando
/// sconfinano nel mese dopo. Conta solo gli appuntamenti in tabella
/// (`totaleConfermati`), gli stessi che il Calendario mostra.
class RipartizioneSettimanale {
  /// Totale degli appuntamenti del mese (la somma delle settimane).
  final int totale;

  /// Appuntamenti per settimana, dalla prima all'ultima del mese.
  final List<int> settimane;

  const RipartizioneSettimanale({required this.totale, required this.settimane});

  /// Es. `24 visite nel mese, settimanali 5+5+5+5+4`.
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

  final settimane = <int>[];
  var totale = 0;
  // Le settimane partono dal primo del mese e si contano a blocchi di 7
  // giorni: l'ultima può essere parziale.
  for (var inizio = primo;
      inizio.month == primo.month && inizio.year == primo.year;
      inizio = inizio.add(const Duration(days: 7))) {
    var sommaSettimana = 0;
    for (var i = 0; i < 7; i++) {
      final giorno = inizio.add(Duration(days: i));
      // Ferma il conteggio a fine mese: i giorni della settimana che cadono
      // nel mese successivo non appartengono a questa ripartizione.
      if (giorno.month != primo.month || giorno.year != primo.year) break;
      sommaSettimana += contatori[giorno]?.totaleConfermati ?? 0;
    }
    settimane.add(sommaSettimana);
    totale += sommaSettimana;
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
