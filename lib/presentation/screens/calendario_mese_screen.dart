import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/screens/appuntamento_edit_screen.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_riga.dart';
import 'package:informatoreMS20/presentation/widgets/nuovo_appuntamento_dialog.dart';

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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendario Mese'),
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

                return Column(
                  children: [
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
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => AppuntamentoEditScreen(
                                            medico: medico,
                                            appuntamento: app,
                                            salvaComeConcordato: true,
                                          ),
                                        ),
                                      );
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
