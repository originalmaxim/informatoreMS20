import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/filtri_pianifica_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/stati_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_dettaglio_dialog.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_riga.dart';
import 'package:informatoreMS20/presentation/widgets/triple_filter_row.dart';
import 'package:informatoreMS20/domain/usecases/esporta_appuntamenti_usecase.dart';
import 'package:file_saver/file_saver.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';
import 'package:informatoreMS20/presentation/screens/storico_medico_screen.dart';

/// true mentre un'esportazione Excel è in corso.
///
/// Serve a impedire il **doppio download**: su web `FileSaver` scarica con un
/// click su un'ancora, ma il pulsante resta toccabile finché il dialog di
/// caricamento non è disegnato. Due tocchi ravvicinati facevano partire due
/// esportazioni e quindi due file identici. Il flag è un provider (non uno
/// stato locale) così vale anche se la schermata viene ricostruita nel
/// frattempo.
final esportazioneInCorsoProvider = StateProvider<bool>((ref) => false);

class ProssimiAppuntamentiScreen extends ConsumerWidget {
  const ProssimiAppuntamentiScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calendarioAsync = ref.watch(calendarioProvider);
    // I filtri di Pianifica sono i PROPRI (non quelli condivisi con Gestisci):
    // qui agiscono sulla generazione, non solo sulla lista.
    final filtri = ref.watch(statoFiltriPianificaProvider);
    final statiSelezionati = ref.watch(statiSelezionatiProvider);
    final medicoMap = ref.watch(medicoByIdProvider);
    final zonaPerMedico = ref.watch(zonaPerMedicoProvider);
    // Per la card condivisa: struttura/indirizzo della fascia e distretto.
    final fasciaById = ref.watch(fasciaByIdProvider);
    final zonaById = ref.watch(zonaByIdProvider);
    final specializzazioniMap = ref.watch(specializzazioneByIdProvider);

    final maxMedici = ref.watch(maxMediciPerGiornoProvider);

    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('Pianifica'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.date_range),
            tooltip: 'Imposta range date',
            onPressed: () {
              _showRangeDialog(context, ref);
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Max $maxMedici medici/giorno',
            onPressed: () {
              _showMaxMediciDialog(context, ref);
            },
          ),
          IconButton(
            icon: ref.watch(esportazioneInCorsoProvider)
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  )
                : const Icon(Icons.file_download),
            tooltip: 'Esporta in Excel',
            // Disabilitato mentre l'esportazione è in corso: è la difesa
            // contro il doppio download su web.
            onPressed: ref.watch(esportazioneInCorsoProvider)
                ? null
                : () {
                    // Non esportare una lista vuota per un caricamento in corso
                    // o in errore: sarebbe un file incompleto senza avviso.
                    final async = ref.read(calendarioProvider);
                    if (!async.hasValue) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            async.hasError
                                ? 'Impossibile esportare: ${async.error}'
                                : 'Attendere il caricamento del calendario prima di esportare.',
                          ),
                          backgroundColor: Theme.of(context).colorScheme.error,
                        ),
                      );
                      return;
                    }
                    _esportaExcel(
                      context,
                      ref,
                      async.requireValue,
                      filtri.zone,
                      zonaPerMedico,
                    );
                  },
          ),
        ],
      ),
      body: Column(
        children: [
          // Filtri ASL / distretto / zona / area / stato
          TripleFilterRow(
            mostraFiltroStati: true,
            mostraFiltroAsl: true,
            provider: FiltriProviders(
              asl: aslPianificaProvider,
              distretti: distrettiPianificaProvider,
              zone: zonePianificaProvider,
              aree: areePianificaProvider,
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: calendarioAsync.when(
              data: (appuntamenti) {
                final bool hasFiltri = !filtri.vuoto;
                // Distretto / Zona / Area NON si riapplicano qui: le proposte
                // sono già generate solo per i medici che passano i filtri
                // (vedi `calendarioProvider`). Filtrarle anche in vista
                // nasconderebbe i concordati dei medici esclusi, che sono righe
                // in tabella e vanno sempre mostrate.
                final proposti = appuntamenti.where((a) {
                  // Filtro per stato: se l'utente ne ha scelti alcuni si
                  // mostrano SOLO quelli, fatto/annullato compresi. Senza
                  // selezione resta il default: gli appuntamenti conclusi
                  // (fatti/annullati) non compaiono in Pianifica.
                  if (statiSelezionati.isNotEmpty) {
                    return statiSelezionati.contains(a.stato);
                  }
                  return !a.stato.isConcluso;
                }).toList();

                // "Saltati": concordati/confermati con data passata e non
                // ancora chiusi. Vengono da giorni diversi, quindi NON si
                // raggruppano per giorno come i futuri: stanno tutti sotto
                // un'unica intestazione, in cima, ordinati per data.
                final scaduti = proposti.where((a) => a.isScaduto).toList()
                  ..sort((a, b) => a.data.compareTo(b.data));
                // I futuri (e gli eventuali conclusi mostrati dal filtro
                // stato) si raggruppano per giorno. Vanno ordinati per data
                // COMPLETA (giorno + ora) prima di raggruppare: `calendarioProvider`
                // restituisce i valori di una mappa e i proposti nascono in un
                // ordine qualsiasi (dipendente dall'ordine dei medici), quindi
                // senza questo sort le card di uno stesso giorno non sono in
                // ordine di orario.
                final futuri = proposti.where((a) => !a.isScaduto).toList()
                  ..sort((a, b) => a.data.compareTo(b.data));

                if (proposti.isEmpty) {
                  return _emptyState(
                    context,
                    filtriAttivi: hasFiltri || statiSelezionati.isNotEmpty,
                  );
                }

                final gruppi = <DateTime, List<CalendarioAppuntamento>>{};
                for (final app in futuri) {
                  gruppi.putIfAbsent(app.soloData, () => []).add(app);
                }
                final chiaviGiorni = gruppi.keys.toList()..sort();

                Widget riga(
                  CalendarioAppuntamento app, {
                  required bool conData,
                }) {
                  final medico = medicoMap[app.medicoId];
                  final fascia = app.fasciaOrariaId != null
                      ? fasciaById[app.fasciaOrariaId]
                      : null;
                  return AppuntamentoRigaCompatta(
                    app: app,
                    medico: medico,
                    specializzazione: medico != null
                        ? specializzazioniMap[medico.specializzazioneId]
                        : null,
                    fascia: fascia,
                    zona: fascia != null ? zonaById[fascia.zonaId]?.nome : null,
                    // Le card di "Saltati" vengono da giorni diversi: senza la
                    // data sarebbero indistinguibili. Nei gruppi per giorno la
                    // data è già nell'intestazione, quindi sarebbe ripetuta.
                    mostraData: conData,
                    onTap: () => _apriDettaglio(context, app, medico, ref),
                    azioneFiltro: IconButton(
                      icon: const Icon(Icons.filter_alt_outlined, size: 18),
                      tooltip: 'Filtra come questo medico',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.all(4),
                      onPressed: () => _apriFiltroDaMedico(
                        context,
                        ref,
                        app,
                      ),
                    ),
                  );
                }

                return ListView(
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    if (scaduti.isNotEmpty) ...[
                      IntestazioneGruppo(
                        titolo: 'Saltati',
                        count: scaduti.length,
                        sottotitolo: 'giorni diversi',
                        colore: Colors.orange.shade800,
                        icona: Icons.history_rounded,
                      ),
                      // Niente raggruppamento per giorno: ogni card porta la
                      // propria data nel blocco orario.
                      ...scaduti.map((app) => riga(app, conData: true)),
                      const SizedBox(height: 8),
                    ],
                    for (final giorno in chiaviGiorni) ...[
                      IntestazioneGruppo(
                        titolo: _etichettaGiorno(giorno),
                        count: gruppi[giorno]!.length,
                      ),
                      ...gruppi[giorno]!.map(
                        (app) => riga(app, conData: false),
                      ),
                    ],
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Errore: $err')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context, {bool filtriAttivi = false}) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.calendar_today_outlined,
            size: 64,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 16),
          Text(
            filtriAttivi
                ? 'Nessun appuntamento con i filtri attivi'
                : 'Nessun appuntamento futuro',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  /// Etichetta dell'intestazione di un gruppo per giorno: "Oggi", "Domani",
  /// oppure "Lunedì 15/12/2026".
  String _etichettaGiorno(DateTime giorno) {
    final oggi = DateTime.now().dateOnly;
    final differenza = giorno.difference(oggi).inDays;
    if (differenza == 0) return 'Oggi';
    if (differenza == 1) return 'Domani';
    if (differenza == -1) return 'Ieri';
    return '${_giornoSettimana(giorno.weekday)} ${giorno.formatItalia()}';
  }

  static String _giornoSettimana(int weekday) => switch (weekday) {
    DateTime.monday => 'Lunedì',
    DateTime.tuesday => 'Martedì',
    DateTime.wednesday => 'Mercoledì',
    DateTime.thursday => 'Giovedì',
    DateTime.friday => 'Venerdì',
    DateTime.saturday => 'Sabato',
    DateTime.sunday => 'Domenica',
    _ => '',
  };

  /// Apre la finestra di dettaglio condivisa (vedi
  /// `widgets/appuntamento_dettaglio_dialog.dart`) e, se l'appuntamento è stato
  /// salvato, rinfresca il calendario.
  ///
  /// Una proposta non è ancora in tabella: si conferma con lo stato
  /// "confermato" e senza "Annulla appuntamento"/"Effettuato" — su una riga che
  /// non esiste non avrebbero un prima.
  Future<void> _apriDettaglio(
    BuildContext context,
    CalendarioAppuntamento app,
    Medico? medico,
    WidgetRef ref,
  ) async {
    final proposto = app.stato == StatoCalendario.proposto;
    final confermato = await mostraAppuntamentoDettaglio(
      context,
      ref,
      app: app,
      medico: medico,
      statoSuConferma: proposto ? StatoCalendario.confermato : null,
      mostraAzioniStato: !proposto,
      messaggioConferma: proposto
          ? 'Appuntamento confermato'
          : 'Appuntamento aggiornato',
    );
    if (confermato) ref.invalidate(calendarioProvider);
  }

  /// Apre il popup "Filtra solo quelli" per il medico toccato, con distretto,
  /// zona e area della fascia **dell'appuntamento** già selezionati.
  ///
  /// Non è un filtro di vista: scrive negli stessi provider di
  /// [TripleFilterRow] (`distrettiPianificaProvider` ecc.), quindi
  /// `calendarioProvider` rigenera e i posti di `maxMediciPerGiorno` si
  /// distribuiscono solo tra i medici che passano — esattamente come toccare i
  /// tre combo in cima.
  ///
  /// La fascia è quella della riga toccata, non la principale del medico: con
  /// due fasce in distretti diversi, filtrare dalla card del distretto 12 deve
  /// proporre il 12, non il 27.
  Future<void> _apriFiltroDaMedico(
    BuildContext context,
    WidgetRef ref,
    CalendarioAppuntamento app,
  ) async {
    // Prima la fascia dell'appuntamento; se la riga non ne ha una (dato
    // vecchio), la principale del medico come ripiego.
    final fascia = (app.fasciaOrariaId != null
            ? ref.read(fasciaByIdProvider)[app.fasciaOrariaId]
            : null) ??
        ref.read(fasciaPrincipaleProvider)[app.medicoId];
    if (fascia == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Questo medico non ha una fascia principale: niente distretto, '
            'zona o area da filtrare.',
          ),
        ),
      );
      return;
    }

    final scelta = await showDialog<_FiltroDaMedicoEsito>(
      context: context,
      // Il dialog legge le anagrafiche con `watch`: distretto, zona e area
      // possono essere ancora in caricamento quando si tocca il pulsante
      // (l'elenco arriva dal calendario, non da quei provider). Risolvendo i
      // nomi già qui resterebbero "Non disponibile" per sempre.
      builder: (ctx) => _FiltroDaMedicoDialog(
        fascia: fascia,
        idArea: fascia.idArea,
        medicoId: app.medicoId,
      ),
    );
    if (scelta == null) return; // Annullato: i filtri restano com'erano.

    // "Togli filtri": lista completa, senza nessun criterio.
    if (scelta.criteri == null) {
      ref.read(aslPianificaProvider.notifier).clearAll();
      ref.read(distrettiPianificaProvider.notifier).clearAll();
      ref.read(zonePianificaProvider.notifier).clearAll();
      ref.read(areePianificaProvider.notifier).clearAll();
      return;
    }

    final criteri = scelta.criteri!;
    ref
        .read(distrettiPianificaProvider.notifier)
        .replaceAll(criteri.contains('distretto') ? {fascia.distrettoId} : {});
    ref
        .read(zonePianificaProvider.notifier)
        .replaceAll(criteri.contains('zona') ? {fascia.zonaId} : {});
    ref.read(areePianificaProvider.notifier).replaceAll(
          criteri.contains('area') && fascia.idArea != null
              ? {fascia.idArea!}
              : {},
        );
  }

  void _showRangeDialog(BuildContext context, WidgetRef ref) {
    final settimaneController = TextEditingController(text: '12');
    DateTime? dataPartenza = DateTime.now();

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Range Appuntamenti'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Data di partenza'),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: dataPartenza ?? DateTime.now(),
                        firstDate: DateTime.now().subtract(
                          const Duration(days: 30),
                        ),
                        lastDate: DateTime.now().add(
                          const Duration(days: 365 * 2),
                        ),
                      );
                      if (picked != null) {
                        setState(() {
                          dataPartenza = picked;
                        });
                      }
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        suffixIcon: Icon(Icons.calendar_today),
                      ),
                      child: Text(
                        dataPartenza?.formatItalia() ?? 'Seleziona data',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Numero di settimane'),
                  TextField(
                    controller: settimaneController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Settimane',
                      suffixText: 'max 52',
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Annulla'),
                ),
                TextButton(
                  onPressed: () {
                    final settimane =
                        int.tryParse(settimaneController.text) ?? 12;
                    if (dataPartenza != null) {
                      ref
                          .read(calendarioRangeProvider.notifier)
                          .setRange(
                            dataPartenza!,
                            dataPartenza!.add(Duration(days: settimane * 7)),
                          );
                    }
                    Navigator.pop(context);
                  },
                  child: const Text('Salva'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showMaxMediciDialog(BuildContext context, WidgetRef ref) {
    final corrente = ref.read(maxMediciPerGiornoProvider);
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Medici per giorno'),
          content: const Text(
            'Numero massimo di medici che possono essere visitati in un giorno.\n\n'
            'La scelta resta salvata per questo utente.',
          ),
          actions: [
            for (final n in [4, 6, 8, 10, 12])
              TextButton(
                onPressed: () {
                  // `imposta` salva la preferenza (per utente): non basta
                  // cambiare lo stato, andrebbe perso al riavvio.
                  ref.read(maxMediciPerGiornoProvider.notifier).imposta(n);
                  Navigator.pop(context);
                },
                child: Text(
                  '$n medici',
                  style: n == corrente
                      ? const TextStyle(fontWeight: FontWeight.bold)
                      : null,
                ),
              ),
          ],
        );
      },
    );
  }

  /// Esporta gli appuntamenti in un file Excel.
  ///
  /// Il flag [esportazioneInCorsoProvider] si alza subito (prima di qualunque
  /// `await`) e si abbassa in `finally`: è quello che impedisce al secondo
  /// tocco di avviare una seconda esportazione e quindi un secondo download.
  Future<void> _esportaExcel(
    BuildContext context,
    WidgetRef ref,
    List<CalendarioAppuntamento> appuntamenti,
    Set<String> zoneSelezionate,
    Map<String, String> zonaPerMedico,
  ) async {
    // Secondo tocco arrivato prima che il pulsante si disabiliti: si ignora.
    if (ref.read(esportazioneInCorsoProvider)) return;
    ref.read(esportazioneInCorsoProvider.notifier).state = true;

    // Filtra gli appuntamenti non conclusi
    final filtrati =
        zoneSelezionate.isEmpty
              ? appuntamenti.where((a) => !a.stato.isConcluso).toList()
              : appuntamenti
                    .where(
                      (a) =>
                          !a.stato.isConcluso &&
                          zoneSelezionate.contains(zonaPerMedico[a.medicoId]),
                    )
                    .toList()
          ..sort((a, b) {
            // Ordina per data, poi per ora all'interno della stessa data
            final dataCmp = a.soloData.compareTo(b.soloData);
            if (dataCmp != 0) return dataCmp;
            return a.oraFormattata.compareTo(b.oraFormattata);
          });

    if (filtrati.isEmpty) {
      ref.read(esportazioneInCorsoProvider.notifier).state = false;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nessun appuntamento da esportare')),
      );
      return;
    }

    // Mostra dialog di caricamento
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Generazione file Excel...'),
          ],
        ),
      ),
    );

    try {
      // Prepara i dati necessari per l'export
      final fasciaMap = ref.read(fasciaByIdProvider);
      final zonaMap = ref.read(zonaByIdProvider);
      final distrettoMap = ref.read(distrettoByCodiceProvider);
      final medicoMapRaw = ref.read(medicoByIdProvider);

      // Risolvi i dati completi
      final medicoMap = <String, Medico>{};
      for (final app in filtrati) {
        if (medicoMapRaw[app.medicoId] != null) {
          medicoMap[app.medicoId] = medicoMapRaw[app.medicoId]!;
        }
      }

      // Genera il file Excel
      final useCase = EsportaAppuntamentiUseCase();
      final bytes = await useCase(
        appuntamenti: filtrati,
        medicoMap: medicoMap,
        fasciaMap: fasciaMap,
        zonaMap: zonaMap,
        distrettoMap: distrettoMap,
      );

      // Genera nome file con timestamp
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final filename = 'appuntamenti_pianificati_$timestamp.xlsx';

      // Salva con FileSaver (cross-platform)
      await FileSaver.instance.saveFile(name: filename, bytes: bytes);

      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('File salvato come: $filename'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Errore durante l\'esportazione: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      // Sempre, anche su errore: senza, il pulsante resterebbe disabilitato
      // per sempre e l'utente non potrebbe più esportare.
      ref.read(esportazioneInCorsoProvider.notifier).state = false;
    }
  }
}

/// Popup "Filtra solo quelli" aperto dal pulsante su una riga di Pianifica.
///
/// Mostra distretto, area e zona della fascia principale del medico toccato.
/// Le spunte partono dallo **stato dei filtri già attivi**: riaprendo il popup
/// si vede quali criteri sono in uso invece di trovarli tutti scoperti.
/// "Filtra" restituisce l'insieme dei campi spuntati; chi lo chiama li scrive
/// nei provider dei filtri, che fanno rigenerare lo scheduler. "Indietro"
/// restituisce null: restano com'erano.
///
/// Legge le anagrafiche con `watch` (e non con un `read` all'apertura): al
/// momento del tocco distretto/zona/area possono essere ancora in caricamento,
/// e i nomi già risolti resterebbero "Non disponibile" per sempre.
class _FiltroDaMedicoDialog extends ConsumerStatefulWidget {
  const _FiltroDaMedicoDialog({
    required this.fascia,
    required this.idArea,
    required this.medicoId,
  });

  final FasciaOraria fascia;
  final String? idArea;

  /// Medico della riga: serve al pulsante storico nella finestra.
  final String medicoId;

  @override
  ConsumerState<_FiltroDaMedicoDialog> createState() =>
      _FiltroDaMedicoDialogState();
}

class _FiltroDaMedicoDialogState
    extends ConsumerState<_FiltroDaMedicoDialog> {
  // Si parte dallo stato dei filtri già attivi, così riaprendo il popup su
  // un'altra riga si vede subito quali criteri sono in uso invece di trovare
  // tutto scoperto. Il popup serve a dire quali dei tre criteri usare:
  // scoperto = non filtra, spuntato = filtra sul valore della fascia mostrata.
  bool _distretto = false;
  bool _zona = false;
  bool _area = false;

  @override
  void initState() {
    super.initState();
    // `read` e non `watch`: è lo stato al momento dell'apertura, poi le
    // spunte sono locali (l'utente le cambia e "Filtra"/"Indietro" decidono).
    _distretto = ref.read(distrettiPianificaProvider).isNotEmpty;
    _zona = ref.read(zonePianificaProvider).isNotEmpty;
    _area = ref.read(areePianificaProvider).isNotEmpty;
  }

  /// Apre lo storico di **tutte** le visite del medico, sopra il popup dei
  /// filtri: lo stesso modulo usato da Pianifica e dalla scheda del medico.
  void _apriStorico() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StoricoMedicoScreen(medicoId: widget.medicoId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fascia = widget.fascia;

    final distretto =
        ref.watch(distrettoByCodiceProvider)[fascia.distrettoId];
    final zona = ref.watch(zonaByIdProvider)[fascia.zonaId];
    final idArea = widget.idArea;
    final area = idArea != null ? ref.watch(areaByIdProvider)[idArea] : null;

    // Un id orfano (dato mancante) disabilita la riga: una spunta senza valore
    // farebbe passare zero medici senza dirlo.
    final distrettoDisponibile = distretto != null;
    final zonaDisponibile = zona != null;
    final areaDisponibile = area != null;

    Widget riga({
      required String titolo,
      required String? valore,
      required bool acceso,
      required bool disponibile,
      required ValueChanged<bool> onChanged,
      required IconData icona,
    }) {
      return CheckboxListTile(
        value: acceso && disponibile,
        onChanged: disponibile ? (v) => onChanged(v ?? false) : null,
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        dense: true,
        secondary: Icon(icona, size: 20, color: cs.onSurfaceVariant),
        title: Text(titolo),
        subtitle: Text(
          disponibile ? (valore ?? '') : 'Non disponibile',
          style: TextStyle(
            fontSize: 12,
            color: disponibile ? cs.onSurfaceVariant : cs.error,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }

    return AlertDialog(
      title: const Text('Filtra solo quelli :'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Le due scorciatoie stanno in cima, sopra i criteri: sono le
            // azioni rapide della finestra e in fondo, come `TextButton`,
            // passavano inosservate. `Wrap` invece di `Row`: a 360 px le due
            // voci possono andare a capo senza traboccare. `tonal` le stacca
            // dal fondo senza competere con "Filtra".
            SizedBox(
              width: double.maxFinite,
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => setState(() {
                      _distretto = distrettoDisponibile;
                      _area = areaDisponibile;
                      _zona = zonaDisponibile;
                    }),
                    icon: const Icon(Icons.done_all_rounded, size: 18),
                    label: const Text('Spunta tutto'),
                  ),
                  // Stessa schermata di Pianifica e della scheda medico. Il
                  // popup resta aperto sotto, così tornando indietro le
                  // spunte sono ancora lì.
                  FilledButton.tonalIcon(
                    onPressed: _apriStorico,
                    icon: const Icon(Icons.history_rounded, size: 18),
                    label: const Text('Storico'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            riga(
              titolo: 'Distretto',
              valore: distretto?.campoDescrittivo,
              acceso: _distretto,
              disponibile: distrettoDisponibile,
              icona: Icons.location_city_rounded,
              onChanged: (v) => setState(() => _distretto = v),
            ),
            riga(
              titolo: 'Area',
              valore: area?.etichetta,
              acceso: _area,
              disponibile: areaDisponibile,
              icona: Icons.grid_view_rounded,
              onChanged: (v) => setState(() => _area = v),
            ),
            riga(
              titolo: 'Zona',
              valore: zona?.nome,
              acceso: _zona,
              disponibile: zonaDisponibile,
              icona: Icons.map_rounded,
              onChanged: (v) => setState(() => _zona = v),
            ),
          ],
        ),
      ),
      actions: [
        // Riporta la lista non filtrata e chiude. Non passa per la conferma:
        // è già un'azione esplicita ("togli i filtri"), e il chiamante svuota
        // i tre provider.
        TextButton(
          onPressed: () => Navigator.pop(context, _FiltroDaMedicoEsito.azzera),
          child: const Text('Togli filtri'),
        ),
        TextButton(
          // Null = nessun cambio: chi chiama lascia i filtri com'erano.
          onPressed: () => Navigator.pop(context),
          child: const Text('Indietro'),
        ),
        FilledButton(
          onPressed: () {
            final scelte = <String>{
              if (_distretto && distrettoDisponibile) 'distretto',
              if (_area && areaDisponibile) 'area',
              if (_zona && zonaDisponibile) 'zona',
            };
            Navigator.pop(context, _FiltroDaMedicoEsito.filtra(scelte));
          },
          child: const Text('Filtra'),
        ),
      ],
    );
  }
}

/// Esito del popup filtro: o "applica questi criteri", o "togli tutti i
/// filtri". Tenere i due casi distinti evita di confondere "Filtra" con tutto
/// scoperto (che sembrerebbe, ma non è, un'azione di reset).
class _FiltroDaMedicoEsito {
  const _FiltroDaMedicoEsito._({required this.criteri});

  /// null = togli i filtri; altrimenti i criteri spuntati (può essere vuoto,
  /// se si preme "Filtra" con nessuna spunta: significa "nessun filtro").
  final Set<String>? criteri;

  static const azzera = _FiltroDaMedicoEsito._(criteri: null);

  factory _FiltroDaMedicoEsito.filtra(Set<String> criteri) =>
      _FiltroDaMedicoEsito._(criteri: criteri);
}
