import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_card.dart';
import 'package:informatoreMS20/presentation/widgets/nuovo_appuntamento_dialog.dart';

class CalendarioMeseScreen extends ConsumerStatefulWidget {
  const CalendarioMeseScreen({super.key});

  @override
  ConsumerState<CalendarioMeseScreen> createState() => _CalendarioMeseScreenState();
}

class _CalendarioMeseScreenState extends ConsumerState<CalendarioMeseScreen> {
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
  final TextEditingController _searchController = TextEditingController();
  List<Medico> _mediciFiltrati = [];

  @override
  void initState() {
    super.initState();
    _selectedDay = _focusedDay;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final calendarioAsync = ref.watch(calendarioProvider);
    final mediciAsync = ref.watch(mediciProvider);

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
                // Tocco su un giorno: si apre direttamente il "Nuovo
                // appuntamento" con la data già compilata su quel giorno (e
                // comunque modificabile). La selezione resta, così la lista
                // sotto mostra il giorno toccato anche chiudendo il dialog.
                mostraNuovoAppuntamentoDialog(
                  context,
                  ref,
                  dataIniziale: selected,
                  titolo: 'Nuovo appuntamento del ${selected.formatItalia()}',
                );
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

                    // Header giorno selezionato
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _selectedDay?.formatItalia() ?? '',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          Text(
                            '${appuntamentiGiorno.length} appuntamenti',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Lista appuntamenti con modifica
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        itemCount: appuntamentiGiorno.length,
                        itemBuilder: (context, index) {
                          final app = appuntamentiGiorno[index];
                          final medicoMap = ref.watch(medicoByIdProvider);
                          final specialMap = ref.watch(specializzazioneByIdProvider);
                          final fasciaMap = ref.watch(fasciaByIdProvider);
                          final medico = medicoMap[app.medicoId];
                          final specializzazione = specialMap[medico?.specializzazioneId];
                          // Recupera struttura/indirizzo dalla fascia dell'appuntamento
                          final fascia = app.fasciaOrariaId != null
                              ? fasciaMap[app.fasciaOrariaId]
                              : null;

                          return AppuntamentoCard(
                            appuntamento: app,
                            nomeMedico: medico?.nomeCompleto,
                            specializzazione: specializzazione?.nome,
                            struttura: fascia?.struttura,
                            indirizzo: fascia?.indirizzo,
                            onMarkDone: () => _markDone(ref, app),
                            onMarkCancelled: () => _markCancelled(ref, app),
                            onMove: () => _showMoveDialog(context, ref, app),
                            onConfirm: app.stato == StatoCalendario.proposto
                                ? () => _confermaAppuntamento(ref, app)
                                : null,
                            onDelete: (app.stato == StatoCalendario.confermato || app.stato == StatoCalendario.concordato)
                                ? () => _eliminaAppuntamento(ref, app)
                                : null,
                          );
                        },
                      ),
                    ),

                    // Ricerca medico per aggiungere manualmente
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: _buildRicercaMedico(mediciAsync),
                    ),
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

  Widget _buildRicercaMedico(AsyncValue<List<Medico>> mediciAsync) {
    final specialMap = ref.watch(specializzazioneByIdProvider);

    return mediciAsync.when(
      data: (medici) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Cerca medico per aggiungere...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _mediciFiltrati = []);
                      },
                    )
                  : null,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (value) {
              if (value.isEmpty) {
                setState(() => _mediciFiltrati = []);
                return;
              }
              setState(() {
                _mediciFiltrati = medici
                    .where((m) {
                      final specializzazione = specialMap[m.specializzazioneId];
                      return m.nomeCompleto.toLowerCase().contains(value.toLowerCase()) ||
                          (specializzazione?.nome.toLowerCase().contains(value.toLowerCase()) ?? false);
                    })
                    .take(5)
                    .toList();
              });
            },
          ),
          if (_mediciFiltrati.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              constraints: const BoxConstraints(maxHeight: 200),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3)),
              ),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _mediciFiltrati.length,
                itemBuilder: (context, index) {
                  final medico = _mediciFiltrati[index];
                  final specializzazione = specialMap[medico.specializzazioneId];
                  return ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                      child: Text(
                        medico.nomeCompleto.isNotEmpty
                            ? medico.nomeCompleto[0].toUpperCase()
                            : '?',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(medico.nomeCompleto),
                    subtitle: Text(specializzazione?.nome ?? ''),
                    trailing: IconButton(
                      icon: const Icon(Icons.add_circle, color: Colors.green),
                      onPressed: () => _aggiungiMedico(context, ref, medico),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
      loading: () => const LinearProgressIndicator(),
      error: (err, stack) => Text('Errore caricamento medici: $err'),
    );
  }

  Future<void> _salvaConEsito(
    WidgetRef ref,
    CalendarioAppuntamento app,
    String messaggioOk, {
    Color? coloreOk,
  }) async {
    try {
      final result = await ref.read(salvaAppuntamentoProvider)(app);
      if (!mounted) return;
      _showSnack(
        result.synced
            ? messaggioOk
            : 'Salvato. In attesa di connessione per sincronizzare.',
        backgroundColor: result.synced ? coloreOk : null,
      );
    } on DataException catch (e) {
      if (!mounted) return;
      _showSnack(e.message, backgroundColor: Theme.of(context).colorScheme.error);
    }
  }

  void _markDone(WidgetRef ref, CalendarioAppuntamento app) {
    _salvaConEsito(
      ref,
      app.copyWith(stato: StatoCalendario.fatto),
      'Appuntamento segnato come fatto',
      coloreOk: Colors.green,
    );
  }

  void _markCancelled(WidgetRef ref, CalendarioAppuntamento app) {
    _salvaConEsito(
      ref,
      app.copyWith(stato: StatoCalendario.annullato),
      'Appuntamento segnato come annullato',
      coloreOk: Colors.red,
    );
  }

  void _confermaAppuntamento(WidgetRef ref, CalendarioAppuntamento app) {
    _salvaConEsito(
      ref,
      app.copyWith(stato: StatoCalendario.confermato),
      'Appuntamento confermato',
      coloreOk: Colors.blue,
    );
  }

  void _eliminaAppuntamento(WidgetRef ref, CalendarioAppuntamento app) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Conferma eliminazione'),
        content: Text('Vuoi eliminare l\'appuntamento con ${app.medicoId}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () async {
              try {
                await ref.read(eliminaAppuntamentoProvider)(app.id);
                if (!mounted) return;
                Navigator.of(context).pop();
                _showSnack('Appuntamento eliminato', backgroundColor: Colors.red);
              } on DataException catch (e) {
                if (!mounted) return;
                Navigator.of(context).pop();
                _showSnack(e.message,
                    backgroundColor: Theme.of(context).colorScheme.error);
              }
            },
            child: const Text('Elimina', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Future<void> _showMoveDialog(
    BuildContext context,
    WidgetRef ref,
    CalendarioAppuntamento app,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: app.soloData,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null || !context.mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(app.data),
    );
    if (time == null || !context.mounted) return;

    final nuovaData = DateTime(
      picked.year,
      picked.month,
      picked.day,
      time.hour,
      time.minute,
    );

    await _salvaConEsito(
      ref,
      app.copyWith(data: nuovaData),
      'Appuntamento spostato a ${nuovaData.formatItalia()} ${nuovaData.formatOrario()}',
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

  void _aggiungiMedico(BuildContext context, WidgetRef ref, Medico medico) {
    showDialog(
      context: context,
      builder: (context) {
        TimeOfDay? oraSelezionata;
        String? selectedFasciaId;

        final fasceAsync = ref.watch(fasceOrarieMedicoProvider(medico.id));

        return StatefulBuilder(
          builder: (context, setStateDialog) => AlertDialog(
            title: Text('Aggiungi ${medico.nomeCompleto}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_today),
                    title: Text(_selectedDay?.formatItalia() ?? ''),
                    subtitle: const Text('Data selezionata'),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.access_time),
                    title: Text(oraSelezionata?.formatTime() ?? 'Seleziona ora'),
                    onTap: () async {
                      final time = await showTimePicker(
                        context: context,
                        initialTime: TimeOfDay.now(),
                      );
                      if (time != null) setStateDialog(() => oraSelezionata = time);
                    },
                  ),
                  const SizedBox(height: 8),
                  // Selezione fascia oraria (obbligatoria)
                  fasceAsync.when(
                    data: (fasce) {
                      if (fasce.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            'Nessuna fascia oraria per questo medico. Aggiungi una fascia nell\'anagrafica del medico.',
                            style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                          ),
                        );
                      }
                      return DropdownButtonFormField<String>(
                        initialValue: selectedFasciaId,
                        isExpanded: true,
                        // Le voci del menu sono su due righe, il campo chiuso
                        // ha l'altezza di una: `selectedItemBuilder` evita che
                        // la Column delle voci venga rimpicciolita lì.
                        itemHeight: null,
                        selectedItemBuilder: (context) => fasce
                            .map((f) => Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${f.inizio.formatTime()} – ${f.fine.formatTime()}${f.nr == 0 ? " (principale)" : ""}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600),
                                  ),
                                ))
                            .toList(),
                        decoration: const InputDecoration(
                          labelText: 'Fascia oraria *',
                          helperText: 'Obbligatoria: indica struttura e indirizzo',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.schedule_rounded),
                        ),
                        items: fasce.map((f) {
                          final hasInfo = (f.struttura != null && f.struttura!.isNotEmpty) ||
                              (f.indirizzo != null && f.indirizzo!.isNotEmpty);
                          return DropdownMenuItem<String>(
                            value: f.id,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${f.inizio.formatTime()} – ${f.fine.formatTime()}${f.nr == 0 ? " (principale)" : ""}',
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (hasInfo)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      [
                                        if (f.struttura != null && f.struttura!.isNotEmpty) f.struttura!,
                                        if (f.indirizzo != null && f.indirizzo!.isNotEmpty) f.indirizzo!,
                                      ].join(' — '),
                                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (v) => setStateDialog(() => selectedFasciaId = v),
                        validator: (v) => v == null ? 'Seleziona la fascia oraria' : null,
                      );
                    },
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: LinearProgressIndicator(),
                    ),
                    error: (err, __) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        'Errore caricamento fasce: $err',
                        style: TextStyle(color: Colors.red.shade700, fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Annulla'),
              ),
              TextButton(
                onPressed: oraSelezionata == null || _selectedDay == null || selectedFasciaId == null
                    ? null
                    : () async {
                        final nuovaData = DateTime(
                          _selectedDay!.year,
                          _selectedDay!.month,
                          _selectedDay!.day,
                          oraSelezionata!.hour,
                          oraSelezionata!.minute,
                        );
                        // Recupero la fascia selezionata per salvare anche fasciaNumero
                        final fasceMedico = fasceAsync.valueOrNull ?? [];
                        final fasciaSelezionata = fasceMedico.firstWhere(
                          (f) => f.id == selectedFasciaId,
                          orElse: () => fasceMedico.isNotEmpty
                              ? fasceMedico.first
                              : throw StateError('Fascia non trovata'),
                        );
                        final nuovoAppuntamento = CalendarioAppuntamento(
                          id: '',
                          medicoId: medico.id,
                          data: nuovaData,
                          stato: StatoCalendario.confermato,
                          fasciaOrariaId: selectedFasciaId, // <-- ID della fascia salvato
                          fasciaNumero: fasciaSelezionata.nr, // sempre `nr` (0 = principale)
                        );
                        try {
                          final result = await ref
                              .read(salvaAppuntamentoProvider)(nuovoAppuntamento);
                          if (!context.mounted) return;
                          Navigator.of(context).pop();
                          _searchController.clear();
                          setState(() => _mediciFiltrati = []);
                          _showSnack(
                            result.synced
                                ? 'Appuntamento aggiunto per ${medico.nomeCompleto}'
                                : 'Appuntamento salvato. In attesa di connessione per sincronizzare.',
                            backgroundColor: result.synced ? Colors.green : null,
                          );
                        } on DataException catch (e) {
                          if (!context.mounted) return;
                          Navigator.of(context).pop();
                          _showSnack(e.message,
                              backgroundColor:
                                  Theme.of(context).colorScheme.error);
                        }
                      },
                child: const Text('Aggiungi'),
              ),
            ],
          ),
        );
      },
    );
  }
}