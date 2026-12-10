import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/periodi_non_lavorativi_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';

/// Finestra di dettaglio di un appuntamento, condivisa da "Pianifica" e dal
/// "Nuovo appuntamento" di "Gestisci" e Calendario.
///
/// Mostra quello che serve il giorno della visita: anagrafica del medico
/// (telefono, annotazioni, prodotti), fascia con struttura, indirizzo completo,
/// zona e distretto. Data, ora e **annotazioni dell'appuntamento** sono
/// modificabili.
///
/// L'annotazione è quella della colonna `annotazioni` di
/// `calendario_appuntamenti`, cioè di **questo** appuntamento: resta distinta
/// da `medici.annotazioni`, che è l'anagrafica del medico e qui è solo letta.
///
/// Ritorna `true` se qualcosa è stato salvato.
///
/// [statoSuConferma] è lo stato scritto dal tasto "Conferma"; `null` mantiene
/// quello attuale (caso di un appuntamento già in calendario, dove "Conferma"
/// serve solo a salvare le modifiche).
///
/// [mostraAzioniStato] accende "Annulla appuntamento" e "Effettuato": si
/// spengono per una proposta non ancora in tabella e per un appuntamento appena
/// creato, dove quelle voci non avrebbero un prima.
///
/// [dataVuota] apre la finestra con la data da scegliere: serve alla nuova
/// scheda proposta dopo un "Effettuato", dove si prefissa una visita futura e
/// la vecchia data non ha senso.
///
/// [statico] apre la finestra in **sola lettura**: niente "Conferma", "Annulla
/// appuntamento" né "Effettuato", e data/ora/annotazioni non modificabili. È
/// l'uso dello Storico, dove un appuntamento concluso si guarda e basta.
///
/// Un appuntamento già **`fatto`** è in sola lettura anche fuori dallo Storico,
/// qualsiasi sia la schermata che apre la scheda: non si riporta ad
/// "annullato", non si ri-segna come effettuato e non si cambiano i dati.
/// Resta solo "Indietro" (più la X in alto). La cancellazione fisica non è in
/// questa scheda: resta dove sta (swipe nelle liste).
Future<bool> mostraAppuntamentoDettaglio(
  BuildContext context,
  WidgetRef ref, {
  required CalendarioAppuntamento app,
  Medico? medico,
  StatoCalendario? statoSuConferma,
  bool mostraAzioniStato = true,
  bool nuovo = false,
  bool dataVuota = false,
  bool statico = false,
  String messaggioConferma = 'Appuntamento aggiornato',
}) async {
  // Presi dall'host prima di aprire la finestra: dopo `Navigator.pop` il
  // context del dialog è smontato, e `ScaffoldMessenger.of`/`Theme.of` su di
  // esso non troverebbero nulla (lo snackbar di conferma non comparirebbe).
  final messenger = ScaffoldMessenger.of(context);
  final coloreErrore = Theme.of(context).colorScheme.error;

  // Id della riga nuova, generato UNA volta sola per questa finestra.
  //
  // Prima ogni `_compila` ne generava uno nuovo: due "Conferma" ravvicinati
  // (doppio tap) producevano due uuid diversi e quindi due righe identiche in
  // tabella — il doppio appuntamento che si vedeva nel calendario. Lo stesso
  // id rende il secondo salvataggio un upsert della stessa riga. Resta pigro:
  // una finestra annullata non consuma nessun uuid.
  String? idNuovo;

  Future<bool> salva(
    CalendarioAppuntamento appuntamento,
    String messaggio,
  ) async {
    try {
      final result = await ref.read(salvaAppuntamentoProvider)(appuntamento);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.synced
                ? messaggio
                : '$messaggio. In attesa di connessione per sincronizzare.',
          ),
        ),
      );
      return true;
    } on DataException catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: coloreErrore),
      );
      return false;
    }
  }

  CalendarioAppuntamento compila(
    CalendarioAppuntamento base,
    _EsitoDettaglio esito, {
    StatoCalendario? stato,
  }) =>
      _compila(
        base,
        esito,
        stato: stato,
        idNuovo: base.id.isEmpty ? (idNuovo ??= const Uuid().v4()) : null,
      );

  final esito = await _apriFinestra(
    context,
    ref,
    app: app,
    medico: medico,
    statoSuConferma: statoSuConferma,
    mostraAzioniStato: mostraAzioniStato,
    nuovo: nuovo,
    dataVuota: dataVuota,
    statico: statico,
    messenger: messenger,
  );
  if (esito == null) return false;

  // Il context della schermata va preservato per la seconda finestra (sposta /
  // prefissa): dopo l'`await` di sopra il suo `mounted` va ricontrollato.
  final hostContext = context;

  switch (esito.azione) {
    case _AzioneDettaglio.indietro:
      return false;
    case _AzioneDettaglio.conferma:
      return salva(
        compila(app, esito, stato: statoSuConferma),
        messaggioConferma,
      );

    case _AzioneDettaglio.annulla:
      return salva(
        compila(app, esito, stato: StatoCalendario.annullato),
        'Appuntamento annullato',
      );

    case _AzioneDettaglio.effettuato:
      return salva(
        compila(app, esito, stato: StatoCalendario.fatto),
        'Appuntamento segnato come effettuato',
      );

    case _AzioneDettaglio.sposta:
    case _AzioneDettaglio.prefissaNuovo:
      // La scheda piena, con i dati del vecchio appuntamento già compilati.
      // Per "sposta" la data è quella attuale (da cambiare); per la nuova
      // visita dopo un "Effettuato" resta vuota e va scelta.
      final prefissa = esito.azione == _AzioneDettaglio.prefissaNuovo;
      final bozza = CalendarioAppuntamento(
        // Id vuoto: lo genera `_compila` solo alla conferma, così una scheda
        // annullata non consuma un uuid.
        id: '',
        medicoId: app.medicoId,
        data: esito.data ?? app.data,
        note: app.note,
        stato: StatoCalendario.concordato,
        fasciaNumero: app.fasciaNumero,
        fasciaOrariaId: app.fasciaOrariaId,
        annotazioni: esito.annotazioni,
      );

      // La finestra è stata chiusa nel frattempo: senza questo controllo
      // `showDialog` lavorerebbe su un context smontato.
      if (!hostContext.mounted) return false;

      final esitoNuovo = await _apriFinestra(
        // Il context della schermata ospite: quello della prima finestra è
        // già stato chiuso e non è più utilizzabile.
        hostContext,
        ref,
        app: bozza,
        medico: medico,
        statoSuConferma: StatoCalendario.concordato,
        mostraAzioniStato: false,
        nuovo: true,
        dataVuota: prefissa,
        statico: false,
        messenger: messenger,
      );
      if (esitoNuovo == null ||
          esitoNuovo.azione != _AzioneDettaglio.conferma) {
        // Scheda nuova annullata: il vecchio appuntamento resta com'era.
        // Nessuno stato è stato scritto finora.
        return false;
      }

      final nuovoAppuntamento = compila(
        bozza,
        esitoNuovo,
        stato: StatoCalendario.concordato,
      );
      final creato = await salva(
        nuovoAppuntamento,
        prefissa ? 'Nuovo appuntamento prefissato' : 'Appuntamento spostato',
      );
      if (!creato) return false;

      // Solo ORA cambia stato il vecchio appuntamento: annullato se spostato,
      // fatto se era una visita conclusa con una nuova prefissata. Se la
      // scheda nuova non viene confermata, qui non si arriva.
      await salva(
        compila(
          app,
          esito,
          stato: prefissa ? StatoCalendario.fatto : StatoCalendario.annullato,
        ),
        prefissa
            ? 'Appuntamento segnato come effettuato'
            : 'Appuntamento precedente annullato',
      );
      return true;
  }
}

/// Costruisce l'appuntamento con i valori della finestra.
///
/// [esito].data è non-null: la finestra non lascia confermare senza data.
/// [idNuovo] è l'id della riga nuova (vedi `idNuovo` in
/// `mostraAppuntamentoDettaglio`): se c'è si usa quello invece di generarne uno
/// nuovo, così due conferme ravvicinate restano la stessa riga.
CalendarioAppuntamento _compila(
  CalendarioAppuntamento base,
  _EsitoDettaglio esito, {
  StatoCalendario? stato,
  String? idNuovo,
}) {
  final data = esito.data!;
  final nota = esito.annotazioni.trim();
  return CalendarioAppuntamento(
    id: base.id.isNotEmpty ? base.id : (idNuovo ?? const Uuid().v4()),
    medicoId: base.medicoId,
    data: DateTime(
      data.year,
      data.month,
      data.day,
      esito.ora.hour,
      esito.ora.minute,
    ),
    note: base.note,
    stato: stato ?? base.stato,
    dataCreazione: base.dataCreazione ?? DateTime.now(),
    fasciaNumero: base.fasciaNumero,
    fasciaOrariaId: base.fasciaOrariaId,
    annotazioni: nota.isEmpty ? null : nota,
  );
}

enum _AzioneDettaglio {
  indietro,
  conferma,
  annulla,
  effettuato,
  sposta,
  prefissaNuovo,
}

class _EsitoDettaglio {
  const _EsitoDettaglio({
    required this.azione,
    required this.data,
    required this.ora,
    required this.annotazioni,
  });

  final _AzioneDettaglio azione;
  final DateTime? data;
  final TimeOfDay ora;
  final String annotazioni;
}

/// Mostra la finestra e ritorna la scelta fatta, senza scrivere nulla.
Future<_EsitoDettaglio?> _apriFinestra(
  BuildContext context,
  WidgetRef ref, {
  required CalendarioAppuntamento app,
  required Medico? medico,
  required StatoCalendario? statoSuConferma,
  required bool mostraAzioniStato,
  required bool nuovo,
  required bool dataVuota,
  required bool statico,
  required ScaffoldMessengerState messenger,
}) {
  var dataScelta = dataVuota ? null : app.soloData;
  var oraScelta = TimeOfDay.fromDateTime(app.data);
  var annotazioniText = app.annotazioni ?? '';

  // "Fatto" è storia: niente modifiche e niente cambio di stato. Si guarda e
  // basta, come nello Storico. `statico` (Storico) resta una sola lettura a
  // prescindere; `fatto` vale in qualunque schermata.
  final solaLettura = statico || app.stato == StatoCalendario.fatto;
  final soloIndietro = app.stato == StatoCalendario.fatto;

  return showDialog<_EsitoDettaglio>(
    context: context,
    builder: (dialogContext) {
      // `Consumer` e non `ref.read`: fascia, zona, distretto e
      // specializzazione arrivano da provider che possono essere ancora in
      // caricamento quando si apre la finestra. Con una lettura una volta sola
      // il dato mancante resterebbe vuoto per sempre — una zona sparita senza
      // che la finestra lo dica.
      return Consumer(
        builder: (dialogContext, dialogRef, _) => StatefulBuilder(
          builder: (dialogContext, setState) {
            final fascia = app.fasciaOrariaId != null
                ? dialogRef.watch(fasciaByIdProvider)[app.fasciaOrariaId]
                : null;
            final zona = fascia != null
                ? dialogRef.watch(zonaByIdProvider)[fascia.zonaId]
                : null;
            final distretto = fascia != null
                ? dialogRef.watch(distrettoByCodiceProvider)[fascia.distrettoId]
                : null;
            final specializzazione = medico != null
                ? dialogRef.watch(
                    specializzazioneByIdProvider,
                  )[medico.specializzazioneId]
                : null;

            final theme = Theme.of(dialogContext);
            final cs = theme.colorScheme;
            final statoMostrato = nuovo ? StatoCalendario.proposto : app.stato;
            final coloreStato = nuovo
                ? cs.primary
                : (app.stato.isConcluso
                      ? Colors.grey.shade400
                      : app.stato.colore);
            final coloreLeggibile = nuovo
                ? cs.primary
                : (app.stato.isConcluso
                      ? Colors.grey.shade600
                      : app.stato.colore);

            final telefono = medico?.telefono?.trim();
            final annotazioniMedico = medico?.annotazioni?.trim();
            final prodotti = medico?.prodotti?.trim();

            _EsitoDettaglio esito(_AzioneDettaglio azione) => _EsitoDettaglio(
              azione: azione,
              data: dataScelta,
              ora: oraScelta,
              annotazioni: annotazioniText,
            );

            Future<void> selezionaData() async {
              if (solaLettura) return;
              final picked = await showDatePicker(
                context: dialogContext,
                initialDate: dataScelta ?? DateTime.now(),
                // Gli appuntamenti "Saltati" sono nel passato: vietare le date
                // passate renderebbe impossibile correggere l'orario di uno di
                // loro senza prima spostarlo nel futuro.
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
              );
              if (picked != null && dialogContext.mounted) {
                setState(() => dataScelta = picked);
              }
            }

            Future<void> selezionaOra() async {
              if (solaLettura) return;
              final picked = await showTimePicker(
                context: dialogContext,
                initialTime: oraScelta,
              );
              if (picked != null && dialogContext.mounted) {
                setState(() => oraScelta = picked);
              }
            }

            void conferma() {
              if (dataScelta == null) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('Seleziona la data')),
                );
                return;
              }
              Navigator.pop(dialogContext, esito(_AzioneDettaglio.conferma));
            }

            /// "Annulla appuntamento": prima si chiede se archiviarlo o
            /// spostarlo. Nel secondo caso non si scrive nulla qui — la
            /// chiamante apre la scheda nuova.
            Future<void> chiediAnnulla() async {
              final sposta = await showDialog<bool>(
                context: dialogContext,
                builder: (ctx) => AlertDialog(
                  title: const Text('Annulla appuntamento'),
                  content: const Text(
                    'Vuoi salvare l\'appuntamento come annullato, oppure '
                    'spostarlo a una nuova data?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Indietro'),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.red.shade700,
                      ),
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Salva come annullato'),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => Navigator.pop(ctx, true),
                      icon: const Icon(Icons.event_repeat_rounded, size: 18),
                      label: const Text('Sposta a nuova data'),
                    ),
                  ],
                ),
              );
              if (sposta == null || !dialogContext.mounted) return;
              Navigator.pop(
                dialogContext,
                esito(
                  sposta ? _AzioneDettaglio.sposta : _AzioneDettaglio.annulla,
                ),
              );
            }

            /// "Effettuato": prima si chiede se prefissare una visita futura,
            /// cioè se creare subito la prossima con i dati di questa.
            Future<void> chiediEffettuato() async {
              final prefissa = await showDialog<bool>(
                context: dialogContext,
                builder: (ctx) => AlertDialog(
                  title: const Text('Appuntamento effettuato'),
                  content: const Text(
                    'Vuoi prefissare un nuovo appuntamento futuro per questo '
                    'medico, con gli stessi dati e la data da scegliere?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Indietro'),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.green.shade700,
                      ),
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Solo effettuato'),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => Navigator.pop(ctx, true),
                      icon: const Icon(Icons.event_available_rounded, size: 18),
                      label: const Text('Prefissa nuova visita'),
                    ),
                  ],
                ),
              );
              if (prefissa == null || !dialogContext.mounted) return;
              Navigator.pop(
                dialogContext,
                esito(
                  prefissa
                      ? _AzioneDettaglio.prefissaNuovo
                      : _AzioneDettaglio.effettuato,
                ),
              );
            }

            // Riga "etichetta → valore": si mostra solo se il valore c'è.
            Widget dato(IconData icona, String etichetta, String? valore) {
              final testo = valore?.trim();
              if (testo == null || testo.isEmpty) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icona, size: 16, color: cs.onSurfaceVariant),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 96,
                      child: Text(
                        etichetta,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(testo, style: const TextStyle(fontSize: 14)),
                    ),
                  ],
                ),
              );
            }

            Widget intestazione(String testo) {
              return Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text(
                  testo,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
            }

            /// Avviso non bloccante quando la data scelta cade in un periodo
            /// di stop (ferie, festivi, chiusure). Un appuntamento lì si può
            /// ancora salvare — può essere una visita straordinaria — ma
            /// l'utente deve vederlo prima di confermare: lo scheduler quei
            /// giorni li salta, quindi è facile sbagliarsi di un giorno.
            Widget avvisoStop() {
              final data = dataScelta;
              if (data == null) return const SizedBox.shrink();
              final stop = dialogRef.watch(giorniNonLavorativiProvider);
              if (!stop.contains(DateTime(data.year, data.month, data.day))) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Questa data è in un periodo non lavorativo: lo scheduler '
                    'non ci pianifica appuntamenti.',
                    style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                  ),
                ),
              );
            }

            return Dialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 16,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 560,
                  maxHeight: MediaQuery.sizeOf(dialogContext).height * 0.92,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: coloreStato.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.event_note_rounded,
                                color: coloreStato,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    medico?.nomeCompleto ??
                                        'Medico sconosciuto',
                                    style: theme.textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 19,
                                    ),
                                  ),
                                  if (specializzazione != null)
                                    Text(
                                      specializzazione.nome,
                                      style: TextStyle(
                                        color: cs.onSurfaceVariant,
                                        fontSize: 13,
                                      ),
                                    ),
                                  const SizedBox(height: 6),
                                  Row(
                                    children: [
                                      _PastigliaStato(
                                        testo: nuovo
                                            ? 'Nuovo'
                                            : statoMostrato.label,
                                        coloreSfondo: coloreStato,
                                        coloreTesto: coloreLeggibile,
                                      ),
                                      // Timestamp di registrazione: quando la
                                      // riga è nata (o è stata rimessa in
                                      // discussione). Accanto allo stato, in
                                      // tono attenuato, per non rubargli la
                                      // scena. Per una riga nuova non c'è un
                                      // "quando": la data è del salvataggio.
                                      if (!nuovo && app.dataCreazione != null) ...[
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            'Registrato: '
                                            '${_dataOraRegistrazione(app.dataCreazione!)}',
                                            // Su un telefono da 360px la riga
                                            // non ci sta accanto alla
                                            // pastiglia: può andare a capo,
                                            // ma non si taglia.
                                            maxLines: 2,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: cs.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Indietro',
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.pop(
                                dialogContext,
                                esito(_AzioneDettaglio.indietro),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              intestazione('Data e ora'),
                              Row(
                                children: [
                                  Expanded(
                                    child: InkWell(
                                      onTap: solaLettura ? null : selezionaData,
                                      borderRadius: BorderRadius.circular(4),
                                      child: InputDecorator(
                                        decoration: InputDecoration(
                                          labelText: 'Data',
                                          suffixIcon: solaLettura
                                              ? null
                                              : const Icon(
                                                  Icons.calendar_today,
                                                ),
                                          isDense: true,
                                          errorText: dataScelta == null
                                              ? 'Da scegliere'
                                              : null,
                                        ),
                                        child: Text(
                                          dataScelta?.formatItalia() ??
                                              'Seleziona data',
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: InkWell(
                                      onTap: solaLettura ? null : selezionaOra,
                                      borderRadius: BorderRadius.circular(4),
                                      child: InputDecorator(
                                        decoration: InputDecoration(
                                          labelText: 'Ora',
                                          suffixIcon: solaLettura
                                              ? null
                                              : const Icon(
                                                  Icons.access_time,
                                                ),
                                          isDense: true,
                                        ),
                                        child: Text(oraScelta.formatTime()),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              avvisoStop(),
                              const SizedBox(height: 16),
                              intestazione('Medico'),
                              dato(Icons.phone_rounded, 'Telefono', telefono),
                              dato(
                                Icons.sticky_note_2_rounded,
                                'Annotazioni medico',
                                annotazioniMedico,
                              ),
                              dato(
                                Icons.medication_rounded,
                                'Prodotti',
                                prodotti,
                              ),
                              const SizedBox(height: 4),
                              intestazione('Annotazioni appuntamento'),
                              if (solaLettura)
                                // Sola lettura: il testo si vede ma non si
                                // tocca. Un campo vuoto non deve far pensare a
                                // un dato mancante, quindi lo si dice.
                                Text(
                                  annotazioniText.trim().isEmpty
                                      ? 'Nessuna annotazione'
                                      : annotazioniText,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: annotazioniText.trim().isEmpty
                                        ? cs.onSurfaceVariant
                                        : cs.onSurface,
                                    fontStyle: annotazioniText.trim().isEmpty
                                        ? FontStyle.italic
                                        : null,
                                  ),
                                )
                              else
                                TextFormField(
                                  initialValue: annotazioniText,
                                  minLines: 1,
                                  maxLines: 4,
                                  keyboardType: TextInputType.multiline,
                                  onChanged: (v) => annotazioniText = v,
                                  decoration: const InputDecoration(
                                    hintText:
                                        'Nota per questa visita (facoltativa)',
                                    border: OutlineInputBorder(),
                                    prefixIcon: Icon(Icons.edit_note_rounded),
                                    isDense: true,
                                  ),
                                ),
                              const SizedBox(height: 16),
                              intestazione('Fascia e luogo'),
                              if (fascia == null)
                                Text(
                                  'Nessuna fascia collegata a questo '
                                  'appuntamento',
                                  style: TextStyle(
                                    color: cs.onSurfaceVariant,
                                    fontSize: 13,
                                  ),
                                )
                              else ...[
                                dato(
                                  Icons.schedule_rounded,
                                  'Fascia',
                                  '${fascia.inizio.formatTime()} – '
                                      '${fascia.fine.formatTime()}',
                                ),
                                dato(
                                  Icons.business_rounded,
                                  'Struttura',
                                  fascia.struttura,
                                ),
                                dato(
                                  Icons.place_rounded,
                                  'Indirizzo',
                                  fascia.indirizzo,
                                ),
                                dato(Icons.map_rounded, 'Zona', zona?.nome),
                                dato(
                                  Icons.location_city_rounded,
                                  'Distretto',
                                  distretto?.campoDescrittivo,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (statico)
                              // Sola lettura: nessuna azione che scriva. Un
                              // solo pulsante, così non c'è un "Conferma" che
                              // sembra salvare qualcosa che non si può cambiare.
                              FilledButton(
                                onPressed: () => Navigator.pop(
                                  dialogContext,
                                  esito(_AzioneDettaglio.indietro),
                                ),
                                child: const Text('Chiudi'),
                              )
                            else if (soloIndietro)
                              // Già fatto: niente "Annulla appuntamento",
                              // niente "Effettuato", niente "Conferma". Anche
                              // se la schermata chiamante non è lo Storico.
                              FilledButton(
                                onPressed: () => Navigator.pop(
                                  dialogContext,
                                  esito(_AzioneDettaglio.indietro),
                                ),
                                child: const Text('Indietro'),
                              )
                            else ...[
                              TextButton(
                                onPressed: () => Navigator.pop(
                                  dialogContext,
                                  esito(_AzioneDettaglio.indietro),
                                ),
                                child: const Text('Indietro'),
                              ),
                              if (mostraAzioniStato) ...[
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.red.shade700,
                                  ),
                                  onPressed: chiediAnnulla,
                                  icon: const Icon(Icons.cancel, size: 18),
                                  label: const Text('Annulla appuntamento'),
                                ),
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.green.shade700,
                                  ),
                                  onPressed: chiediEffettuato,
                                  icon: const Icon(Icons.check, size: 18),
                                  label: const Text('Effettuato'),
                                ),
                              ],
                              ElevatedButton(
                                onPressed: conferma,
                                child: const Text('Conferma'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    },
  );
}

/// Data e ora di registrazione in forma compatta: `dd/MM/yyyy HH:mm`.
String _dataOraRegistrazione(DateTime d) =>
    '${d.formatItalia()} ${d.formatOrario()}';

/// Pastiglia colorata con lo stato dell'appuntamento (o "Nuovo").
class _PastigliaStato extends StatelessWidget {
  const _PastigliaStato({
    required this.testo,
    required this.coloreSfondo,
    required this.coloreTesto,
  });

  final String testo;
  final Color coloreSfondo;
  final Color coloreTesto;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: coloreSfondo.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        testo,
        style: TextStyle(
          color: coloreTesto,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
