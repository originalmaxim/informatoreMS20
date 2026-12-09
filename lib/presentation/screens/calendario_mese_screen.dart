import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/periodi_non_lavorativi_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_dettaglio_dialog.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_riga.dart';
import 'package:informatoreMS20/presentation/widgets/nuovo_appuntamento_dialog.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';

class CalendarioMeseScreen extends ConsumerStatefulWidget {
  const CalendarioMeseScreen({super.key});

  @override
  ConsumerState<CalendarioMeseScreen> createState() => _CalendarioMeseScreenState();
}

class _CalendarioMeseScreenState extends ConsumerState<CalendarioMeseScreen> {
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  @override
  void initState() {
    super.initState();
    _selectedDay = _focusedDay;
  }

  @override
  Widget build(BuildContext context) {
    final calendarioAsync = ref.watch(calendarioProvider);
    final giorniStop = ref.watch(giorniNonLavorativiProvider);

    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('Calendario'),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
        foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
      ),
      body: Column(
        children: [
          // Calendario
          Container(
            margin: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: TableCalendar(
              // La settimana del calendario parte da lunedì. Il default della
              // libreria è domenica, ed è da lì che veniva la colonna "Sun".
              startingDayOfWeek: StartingDayOfWeek.monday,
              // Senza questo formatter `TableCalendar` userebbe `intl` in
              // inglese ("Sun", "Mon"…): la riga è qui scritta in italiano,
              // nell'ordine della settimana italiana.
              daysOfWeekStyle: const DaysOfWeekStyle(
                // Una lettera sola: "Lun Mar Mer..." non entra nelle colonne
                // del mese su telefono.
                dowTextFormatter: _inizialeGiorno,
              ),
              // Anche il titolo del mese verrebbe da `DateFormat.yMMMM` in
              // inglese ("December 2026"): qui è scritto in italiano.
              headerStyle: const HeaderStyle(
                titleTextFormatter: _titoloMese,
              ),
              firstDay: DateTime.now().subtract(const Duration(days: 30)),
              lastDay: DateTime.now().add(const Duration(days: 365)),
              focusedDay: _focusedDay,
              selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
              onDaySelected: (selected, focused) {
                setState(() {
                  _selectedDay = selected;
                  _focusedDay = focused;
                });
              },
              onPageChanged: (focused) {
                setState(() => _focusedDay = focused);
              },
              calendarStyle: CalendarStyle(
                markerSize: 8,
                markersMaxCount: 3,
                markersAnchor: 1.0,
                todayDecoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                  shape: BoxShape.circle,
                ),
                todayTextStyle: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontWeight: FontWeight.bold,
                ),
                selectedDecoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary,
                  shape: BoxShape.circle,
                ),
                cellMargin: const EdgeInsets.all(6),
              ),
              calendarBuilders: CalendarBuilders(
                // Giorni di stop (ferie, festivi, chiusure): fondo rosso
                // tenue e testo rosso, sullo stesso giorno che lo scheduler
                // salta. Restano selezionabili: un appuntamento in tabella
                // che cade lì va comunque potuto aprire.
                defaultBuilder: (context, day, focusedDay) {
                  final g = DateTime(day.year, day.month, day.day);
                  if (!giorniStop.contains(g)) return null;
                  return _cellaStop(context, day);
                },
                outsideBuilder: (context, day, focusedDay) {
                  final g = DateTime(day.year, day.month, day.day);
                  if (!giorniStop.contains(g)) return null;
                  return _cellaStop(context, day, attenuata: true);
                },
                markerBuilder: (context, date, events) {
                  final giorno = DateTime(date.year, date.month, date.day);
                  final contatore = ref.watch(contatoreDelGiornoProvider(giorno));

                  // I proposti non compaiono nel Calendario (come in
                  // Gestisci): niente badge blu, restano solo gli
                  // appuntamenti della tabella. Le proposte dello scheduler
                  // si confermano da Pianifica.
                  if (contatore.totaleConfermati == 0) {
                    return const SizedBox.shrink();
                  }

                  return Positioned(
                    bottom: 4,
                    child: _buildBadge(contatore.totaleConfermati, Colors.teal),
                  );
                },
              ),
            ),
          ),

          // Lista appuntamenti del giorno
          Expanded(
            child: calendarioAsync.when(
              data: (appuntamenti) {
                // Come in Gestisci, i proposti dello scheduler non entrano
                // nella lista: questo calendario mostra gli appuntamenti
                // della tabella. Le proposte si confermano da Pianifica.
                final appuntamentiGiorno = _selectedDay != null
                    ? ref
                        .watch(appuntamentiDelGiornoProvider(_selectedDay!))
                        .where((a) => a.stato != StatoCalendario.proposto)
                        .toList()
                    : <CalendarioAppuntamento>[];

                // Riepilogo del mese visualizzato: totale e ripartizione
                // settimanale (es. "24 visite nel mese, settimanali
                // 5+5+5+5+4"). Sotto il calendario, sopra la lista del giorno.
                final ripartizione = ref.watch(
                  ripartizioneSettimanaleProvider(
                    DateTime(_focusedDay.year, _focusedDay.month, 1),
                  ),
                );

                // Dati per la riga compatta, la stessa di Gestisci.
                final mediciById = ref.watch(medicoByIdProvider);
                final specialMap = ref.watch(specializzazioneByIdProvider);
                final fasceById = ref.watch(fasciaByIdProvider);
                final distrettoByCodice = ref.watch(distrettoByCodiceProvider);

                // Il giorno selezionato è in un periodo di stop: la lista
                // resta (un appuntamento in tabella lì va potuto aprire), ma
                // si dice che non è un giorno pianificato.
                final giornoStop = _selectedDay != null &&
                    giorniStop.contains(DateTime(
                      _selectedDay!.year,
                      _selectedDay!.month,
                      _selectedDay!.day,
                    ));

                return Column(
                  children: [
                    if (giornoStop) _bannerGiornoStop(),
                    // Riepilogo settimanale del mese
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Text(
                        ripartizione.descrizione,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),

                    // Elenco compatto del giorno selezionato
                    Expanded(
                      child: appuntamentiGiorno.isEmpty
                          ? _buildGiornoVuoto()
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 8),
                              itemCount: appuntamentiGiorno.length,
                              itemBuilder: (context, index) {
                                final app = appuntamentiGiorno[index];
                                final medico = mediciById[app.medicoId];
                                final fascia = app.fasciaOrariaId != null
                                    ? fasceById[app.fasciaOrariaId]
                                    : null;

                                return AppuntamentoRigaCompatta(
                                  app: app,
                                  medico: medico,
                                  specializzazione: medico != null
                                      ? specialMap[medico.specializzazioneId]
                                      : null,
                                  fascia: fascia,
                                  distretto: fascia != null
                                      ? distrettoByCodice[fascia.distrettoId]
                                      : null,
                                  onTap: () {
                                    if (medico != null) {
                                      _apriDettaglio(app, medico);
                                    }
                                  },
                                  // Swipe per eliminare solo sulle righe in
                                  // tabella, chiedendo sempre conferma.
                                  onDismiss: app.esisteSuServer
                                      ? () => _confermaEliminazione(app)
                                      : null,
                                );
                              },
                            ),
                    ),

                    // Pulsante "Aggiungi": occupa il posto della vecchia
                    // ricerca medico. La data è quella del giorno selezionato;
                    // senza selezione il pulsante resta disabilitato e mostra
                    // il segnaposto __/__/____.
                    _buildBottoneAggiungi(),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Center(child: Text('Errore: $err')),
            ),
          ),
        ],
      ),
    );
  }

  /// Striscia sotto il calendario quando il giorno selezionato è in un
  /// periodo non lavorativo.
  Widget _bannerGiornoStop() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.event_busy_rounded, size: 18, color: Colors.red.shade700),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Giorno non lavorativo: non viene pianificato.',
              style: TextStyle(color: Colors.red.shade700, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  /// Cella del calendario per un giorno di stop. Fuori tema resta la stessa
  /// forma del default (cerchio) ma attenuata, come fa `TableCalendar`.
  Widget _cellaStop(BuildContext context, DateTime day, {bool attenuata = false}) {
    final rosso = Colors.red.shade700;
    return Container(
      margin: const EdgeInsets.all(4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: attenuata ? 0.06 : 0.10),
        shape: BoxShape.circle,
        border: Border.all(color: rosso.withValues(alpha: attenuata ? 0.3 : 0.6)),
      ),
      child: Text(
        '${day.day}',
        style: TextStyle(
          color: rosso.withValues(alpha: attenuata ? 0.45 : 1.0),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildBadge(int count, Color color) {
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
      child: Text(
        '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  /// Giorno senza appuntamenti: l'invito è il pulsante "Aggiungi".
  Widget _buildGiornoVuoto() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.event_available_rounded, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 8),
          Text(
            'Nessun appuntamento',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(color: Colors.grey.shade600),
          ),
          const SizedBox(height: 4),
          Text(
            'Usa il pulsante Aggiungi qui sotto',
            style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
          ),
        ],
      ),
    );
  }

  void _showSnack(String message, {Color? backgroundColor}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: backgroundColor,
      ),
    );
  }

  /// Chiede conferma e cancella. Ritorna true solo se la cancellazione è stata
  /// confermata e portata a termine: lo swipe della riga usa questo valore per
  /// sapere se animare via la card.
  Future<bool> _confermaEliminazione(CalendarioAppuntamento app) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Elimina appuntamento'),
        content: Text(
          'Eliminare l\'appuntamento del ${app.soloData.formatItalia()} alle ${app.oraFormattata}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );

    if (confirm != true) return false;

    try {
      await ref.read(eliminaAppuntamentoProvider)(app.id);
      if (!mounted) return true;
      _showSnack('Appuntamento eliminato');
      return true;
    } on DataException catch (e) {
      if (!mounted) return false;
      _showSnack(e.message, backgroundColor: Theme.of(context).colorScheme.error);
      return false;
    }
  }

  /// Apre la finestra di dettaglio condivisa con Pianifica e Gestisci, invece
  /// della vecchia schermata "Modifica Appuntamento". Lo stato non cambia con
  /// "Conferma": l'appuntamento è già in tabella.
  Future<void> _apriDettaglio(
    CalendarioAppuntamento app,
    Medico medico,
  ) async {
    final salvato = await mostraAppuntamentoDettaglio(
      context,
      ref,
      app: app,
      medico: medico,
      statoSuConferma: null,
      messaggioConferma: 'Appuntamento aggiornato',
    );
    if (salvato) ref.invalidate(calendarioProvider);
  }

  /// Pulsante in fondo alla lista: largo e centrato, occupa il posto della
  /// vecchia ricerca medico. La data è quella del giorno selezionato; senza
  /// selezione il pulsante è disabilitato e mostra il segnaposto __/__/____.
  Widget _buildBottoneAggiungi() {
    final giorno = _selectedDay;
    final etichetta = giorno == null ? '__/__/____' : giorno.formatItalia();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: FilledButton.icon(
          onPressed: giorno == null ? null : _showAddDialog,
          icon: const Icon(Icons.add),
          label: Text('Aggiungi al $etichetta'),
        ),
      ),
    );
  }

  /// Apre il "Nuovo appuntamento" con la data del giorno selezionato già
  /// compilata (e comunque modificabile dal campo "Data").
  Future<void> _showAddDialog() {
    final giorno = _selectedDay;
    if (giorno == null) return Future.value();
    return mostraNuovoAppuntamentoDialog(
      context,
      ref,
      dataIniziale: giorno,
      titolo: 'Nuovo appuntamento del ${giorno.formatItalia()}',
    );
  }
}

/// Iniziale del giorno della settimana in italiano.
///
/// Scritta qui e non via `intl`: `TableCalendar` chiama `DateFormat` con la
/// sua locale, che senza i dati caricati lancerebbe `LocaleDataException` e
/// il calendario non si disegnerebbe. Sette lettere fisse non costano nulla
/// da mantenere e non dipendono dall'inizializzazione.
String _inizialeGiorno(DateTime day, dynamic locale) {
  const iniziali = ['L', 'M', 'M', 'G', 'V', 'S', 'D']; // lunedì → domenica
  return iniziali[day.weekday - 1];
}

/// Titolo del mese in italiano ("dicembre 2026").
///
/// Come [_inizialeGiorno], non passa da `intl`: senza i dati della locale
/// caricati `TableCalendar` solleverebbe `LocaleDataException` e il
/// calendario non si disegnerebbe. I nomi dei mesi sono dodici, scritti qui.
String _titoloMese(DateTime mese, dynamic locale) {
  const mesi = [
    'gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno',
    'luglio', 'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre',
  ];
  return '${mesi[mese.month - 1]} ${mese.year}';
}
