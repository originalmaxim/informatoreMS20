import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_selezionate_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretti_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/stati_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_dettaglio_dialog.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_riga.dart';
import 'package:informatoreMS20/presentation/widgets/triple_filter_row.dart';
import 'package:informatoreMS20/domain/usecases/esporta_appuntamenti_usecase.dart';
import 'package:file_saver/file_saver.dart';

class ProssimiAppuntamentiScreen extends ConsumerWidget {
  const ProssimiAppuntamentiScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final calendarioAsync = ref.watch(calendarioProvider);
    final zoneSelezionate = ref.watch(zoneSelezionateProvider);
    final distrettiSelezionati = ref.watch(distrettiSelezionatiProvider);
    final areeSelezionate = ref.watch(areeSelezionateProvider);
    final statiSelezionati = ref.watch(statiSelezionatiProvider);
    final fasciaPrincipaleMap = ref.watch(fasciaPrincipaleProvider);
    final medicoMap = ref.watch(medicoByIdProvider);
    final zonaPerMedico = ref.watch(zonaPerMedicoProvider);
    final distrettoPerMedico = ref.watch(distrettoPerMedicoProvider);
    // Per la card condivisa: struttura/indirizzo della fascia e distretto.
    final fasciaById = ref.watch(fasciaByIdProvider);
    final distrettoByCodice = ref.watch(distrettoByCodiceProvider);
    final specializzazioniMap = ref.watch(specializzazioneByIdProvider);

    final maxMedici = ref.watch(maxMediciPerGiornoProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pianifica'),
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
            icon: const Icon(Icons.file_download),
            tooltip: 'Esporta in Excel',
            onPressed: () {
              // Non esportare una lista vuota per un caricamento in corso o in
              // errore: sarebbe un file incompleto senza alcun avviso.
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
                zoneSelezionate,
                zonaPerMedico,
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Filtri distretto / zona / area / stato
          const TripleFilterRow(mostraFiltroStati: true),
          const Divider(height: 1),
          Expanded(
            child: calendarioAsync.when(
              data: (appuntamenti) {
                final bool hasFiltri =
                    zoneSelezionate.isNotEmpty ||
                    distrettiSelezionati.isNotEmpty ||
                    areeSelezionate.isNotEmpty;
                final proposti = appuntamenti.where((a) {
                  // Filtro per stato: se l'utente ne ha scelti alcuni si
                  // mostrano SOLO quelli, fatto/annullato compresi. Senza
                  // selezione resta il default: gli appuntamenti conclusi
                  // (fatti/annullati) non compaiono in Pianifica.
                  if (statiSelezionati.isNotEmpty) {
                    if (!statiSelezionati.contains(a.stato)) return false;
                  } else if (a.stato.isConcluso) {
                    return false;
                  }
                  if (!hasFiltri) return true;
                  // Filtro per zona
                  if (zoneSelezionate.isNotEmpty &&
                      !zoneSelezionate.contains(zonaPerMedico[a.medicoId])) {
                    return false;
                  }
                  // Filtro per distretto
                  if (distrettiSelezionati.isNotEmpty) {
                    final distretto = distrettoPerMedico[a.medicoId];
                    if (distretto == null ||
                        !distrettiSelezionati.contains(distretto.codice)) {
                      return false;
                    }
                  }
                  // Filtro per area della fascia principale del medico
                  if (areeSelezionate.isNotEmpty) {
                    final idArea = fasciaPrincipaleMap[a.medicoId]?.idArea;
                    if (idArea == null || !areeSelezionate.contains(idArea)) {
                      return false;
                    }
                  }
                  return true;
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
                    distretto: fascia != null
                        ? distrettoByCodice[fascia.distrettoId]
                        : null,
                    // Le card di "Saltati" vengono da giorni diversi: senza la
                    // data sarebbero indistinguibili. Nei gruppi per giorno la
                    // data è già nell'intestazione, quindi sarebbe ripetuta.
                    mostraData: conData,
                    onTap: () => _apriDettaglio(context, app, medico, ref),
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
  void _esportaExcel(
    BuildContext context,
    WidgetRef ref,
    List<CalendarioAppuntamento> appuntamenti,
    Set<String> zoneSelezionate,
    Map<String, String> zonaPerMedico,
  ) async {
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
    }
  }
}
