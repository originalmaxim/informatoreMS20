import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';

/// Schermata per modificare o eliminare un appuntamento concordato.
/// Mostra informazioni medico in sola lettura e permette modifica appuntamento.
class AppuntamentoEditScreen extends ConsumerStatefulWidget {
  final Medico medico;
  final CalendarioAppuntamento appuntamento;
  final bool salvaComeConcordato;

  const AppuntamentoEditScreen({
    super.key,
    required this.medico,
    required this.appuntamento,
    this.salvaComeConcordato = false,
  });

  @override
  ConsumerState<AppuntamentoEditScreen> createState() =>
      _AppuntamentoEditScreenState();
}

class _AppuntamentoEditScreenState
    extends ConsumerState<AppuntamentoEditScreen> {
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;

  /// Fascia scelta nella tendina. `null` finché l'utente non tocca nulla: in
  /// quel caso si ripiega sulla fascia dell'appuntamento. Serve a tenere
  /// allineato il riepilogo sotto la tendina senza rileggere dal server.
  int? _fasciaNrScelta;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.appuntamento.soloData;
    _selectedTime = TimeOfDay.fromDateTime(widget.appuntamento.data);
  }

  @override
  Widget build(BuildContext context) {
    final fasceAsync = ref.watch(fasceOrarieMedicoProvider(widget.medico.id));
    final zonaById = ref.watch(zonaByIdProvider);
    final distrettoByCodice = ref.watch(distrettoByCodiceProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Modifica Appuntamento'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.delete, color: Colors.red),
            onPressed: _elimina,
          ),
        ],
      ),
      // La zona non è più essenziale: compare solo nel riepilogo della fascia
      // scelta. Non c'è quindi motivo di bloccare l'intera schermata su un
      // caricamento (o un errore) delle zone: `zonaByIdProvider` restituisce
      // una mappa vuota e il riepilogo omette semplicemente la riga.
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Sezione medico in sola lettura: nome + ultima visita. Zona ed
          // etichetta "Medico" sono state tolte per risparmiare spazio; la
          // zona si vede comunque nel riepilogo della fascia scelta.
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.medico.nomeCompleto,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildUltimaVisita(),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Data e orario: nessuna etichetta di sezione, i due campi hanno già
          // le proprie label ("Data" / "Ora"). Il pulsante di salvataggio è
          // subito sotto, così non serve un'altra intestazione.
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: _selezionaData,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Data',
                      suffixIcon: Icon(Icons.calendar_today),
                    ),
                    child: Text(
                      _selectedDate?.formatItalia() ?? 'Seleziona data',
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: _selezionaOra,
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Ora',
                      suffixIcon: Icon(Icons.access_time),
                    ),
                    child: Text(_selectedTime?.formatTime() ?? 'Seleziona ora'),
                  ),
                ),
              ),
            ],
          ),
          // Selezione fascia oraria
          fasceAsync.when(
            data: (fasce) {
              // Si mostra/usa `nr` (0 = principale), lo stesso numero che
              // scrivono scheduler e schermate di creazione: così
              // `fasciaNumero` e `fasciaOrariaId` non possono divergere.
              final ordinate = [...fasce]..sort((a, b) => a.nr.compareTo(b.nr));
              if (ordinate.isEmpty) return const SizedBox.shrink();

              // Fascia corrente: la scelta dell'utente, altrimenti quella
              // dell'appuntamento (con ripiego sul numero salvato per i dati
              // vecchi che non hanno id).
              final nrCorrente =
                  _fasciaNrScelta ??
                  ordinate
                      .where((f) => f.id == widget.appuntamento.fasciaOrariaId)
                      .map((f) => f.nr)
                      .firstOrNull ??
                  widget.appuntamento.fasciaNumero ??
                  ordinate.first.nr;
              final fasciaCorrente = ordinate.firstWhere(
                (f) => f.nr == nrCorrente,
                orElse: () => ordinate.first,
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 16),
                  Text(
                    'Fascia Oraria',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  // La tendina compare solo se c'è davvero una scelta da
                  // fare; con una sola fascia il riepilogo sotto basta.
                  if (ordinate.length > 1) ...[
                    DropdownButtonFormField<int>(
                      // `initialValue` + key: il FormField tiene il proprio
                      // stato, quindi la key legata al nr garantisce che il
                      // campo mostri sempre la fascia corrente.
                      key: ValueKey(nrCorrente),
                      initialValue: nrCorrente,
                      isExpanded: true,
                      // Le voci sono su più righe, ma il campo chiuso ha
                      // l'altezza di UNA riga: senza `itemHeight: null` e
                      // `selectedItemBuilder` la stessa Column verrebbe usata
                      // anche lì e traboccherebbe.
                      itemHeight: null,
                      selectedItemBuilder: (context) => ordinate
                          .map(
                            (f) => Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                _titoloFascia(f),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                      items: ordinate
                          .map(
                            (f) => DropdownMenuItem<int>(
                              value: f.nr,
                              child: _voceFascia(f),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v == null) return;
                        final scelta = ordinate.firstWhere((f) => f.nr == v);
                        setState(() => _fasciaNrScelta = scelta.nr);
                        // Si aggiornano ENTRAMBI i campi: l'id è quello che
                        // conta per struttura/indirizzo, il numero è
                        // ridondante.
                        ref.read(salvaAppuntamentoProvider)(
                          widget.appuntamento.copyWith(
                            fasciaNumero: scelta.nr,
                            fasciaOrariaId: scelta.id,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                  _buildDettaglioFascia(
                    fasciaCorrente,
                    zonaById,
                    distrettoByCodice,
                  ),
                ],
              );
            },
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _salva,
            child: const Text('Salva Modifiche'),
          ),
        ],
      ),
    );
  }

  /// Riga singola con cui la tendina mostra la fascia scelta da chiusa.
  String _titoloFascia(FasciaOraria fascia) {
    final orario =
        '${fascia.inizio.formatTime()} – ${fascia.fine.formatTime()}';
    final indirizzo = fascia.indirizzo?.trim();
    if (indirizzo == null || indirizzo.isEmpty) return orario;
    return '$orario · $indirizzo';
  }

  /// Voce della tendina: orario in evidenza, poi giorni, struttura e
  /// indirizzo. Sostituisce il vecchio "Fascia N (principale)", che occupava
  /// una riga senza dire né dove si va né quando è valida.
  Widget _voceFascia(FasciaOraria fascia) {
    final dettagli = <String>[
      if (fascia.struttura != null && fascia.struttura!.trim().isNotEmpty)
        fascia.struttura!.trim(),
      if (fascia.indirizzo != null && fascia.indirizzo!.trim().isNotEmpty)
        fascia.indirizzo!.trim(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${fascia.inizio.formatTime()} – ${fascia.fine.formatTime()}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            _giorniLabel(fascia),
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (dettagli.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              dettagli.join(' — '),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
  }

  /// Giorni di validità in forma compatta. Con tutti i giorni selezionati
  /// scrivere sette sigle è rumore: si dice "Tutti i giorni", come già fa la
  /// lista delle fasce in anagrafica medico.
  String _giorniLabel(FasciaOraria fascia) {
    if (fascia.tuttiIGiorni) return 'Tutti i giorni';
    final giorni = fascia.giorniSettimana!;
    if (giorni.length == GiornoSettimana.values.length) return 'Tutti i giorni';
    return giorni.map((g) => g.labelBreve).join(' ');
  }

  /// Riepilogo della fascia scelta: orario, indirizzo, distretto e zona.
  Widget _buildDettaglioFascia(
    FasciaOraria fascia,
    Map<String, Zona> zonaById,
    Map<int, Distretto> distrettoByCodice,
  ) {
    final cs = Theme.of(context).colorScheme;
    final zona = zonaById[fascia.zonaId];
    final distretto = distrettoByCodice[fascia.distrettoId];
    final indirizzo = fascia.indirizzo?.trim();
    final struttura = fascia.struttura?.trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _rigaDettaglio(
            Icons.schedule_rounded,
            '${fascia.inizio.formatTime()} – ${fascia.fine.formatTime()}',
            evidenzia: true,
            prima: true,
          ),
          _rigaDettaglio(Icons.event_repeat_rounded, _giorniLabel(fascia)),
          if (struttura != null && struttura.isNotEmpty)
            _rigaDettaglio(Icons.business_rounded, struttura),
          if (indirizzo != null && indirizzo.isNotEmpty)
            _rigaDettaglio(Icons.place_rounded, indirizzo),
          if (distretto != null)
            _rigaDettaglio(
              Icons.location_city_rounded,
              'Distretto ${distretto.nrDistretto} - ${distretto.descrizione}',
            ),
          if (zona != null)
            _rigaDettaglio(null, zona.nome, pallino: zona.colore),
        ],
      ),
    );
  }

  /// Una riga del riepilogo. [icona] e [pallino] sono alternativi: il pallino
  /// colorato serve alla zona, che si riconosce dal colore.
  Widget _rigaDettaglio(
    IconData? icona,
    String testo, {
    bool evidenzia = false,
    bool prima = false,
    Color? pallino,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      // Nessuno spazio sopra la prima riga: il padding del contenitore basta.
      padding: EdgeInsets.only(top: prima ? 0 : 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pallino != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: pallino,
                  shape: BoxShape.circle,
                ),
              ),
            )
          else if (icona != null)
            Icon(icona, size: 14, color: cs.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              testo,
              style: TextStyle(
                fontSize: evidenzia ? 14 : 13,
                fontWeight: evidenzia ? FontWeight.w700 : FontWeight.normal,
                color: evidenzia ? cs.onSurface : cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUltimaVisita() {
    // Trova l'ultima visita fatta per questo medico
    final calendarioAsync = ref.watch(calendarioProvider);

    return calendarioAsync.when(
      data: (appuntamenti) {
        final ultimaVisita =
            appuntamenti
                .where(
                  (a) =>
                      a.medicoId == widget.medico.id &&
                      a.stato == StatoCalendario.fatto,
                )
                .toList()
              ..sort((a, b) => b.soloData.compareTo(a.soloData));

        if (ultimaVisita.isEmpty) {
          return Text(
            'Nessuna visita precedente',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Colors.grey,
              fontStyle: FontStyle.italic,
            ),
          );
        }

        return Text(
          'Ultima visita: ${ultimaVisita.first.soloData.formatItalia()}',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: Colors.grey.shade600),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }

  Future<void> _selezionaData() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _selezionaOra() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked != null && mounted) {
      setState(() => _selectedTime = picked);
    }
  }

  Future<void> _salva() async {
    if (_selectedDate == null || _selectedTime == null) return;

    final nuovaData = DateTime(
      _selectedDate!.year,
      _selectedDate!.month,
      _selectedDate!.day,
      _selectedTime!.hour,
      _selectedTime!.minute,
    );

    final aggiornamento = widget.appuntamento.copyWith(data: nuovaData);
    // Se salvaComeConcordato è true e lo stato era "proposto", diventa "concordato"
    // Altrimenti mantiene lo stato esistente (confermato, fatto, ecc.)
    final salvataggio =
        widget.salvaComeConcordato &&
            widget.appuntamento.stato == StatoCalendario.proposto
        ? aggiornamento.copyWith(stato: StatoCalendario.concordato)
        : aggiornamento;

    try {
      final result = await ref.read(salvaAppuntamentoProvider)(salvataggio);

      ref.invalidate(calendarioProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.synced
                  ? 'Appuntamento aggiornato'
                  : 'Salvato. In attesa di connessione per sincronizzare.',
            ),
          ),
        );
        Navigator.of(context).pop();
      }
    } on DataException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _elimina() async {
    // Un proposto è solo generato in memoria: non è una riga in tabella e una
    // cancellazione non toccherebbe nulla, sparendo solo da questa schermata —
    // e ricomparendo alla prossima generazione del calendario. Per toglierlo
    // davvero dall'elenco lo si salva come "annullato": nell'unione finale lo
    // stato annullato ha priorità sul proposto generato, quindi resta come
    // traccia e non viene rigenerato.
    final inTabella = widget.appuntamento.esisteSuServer;

    final conferma = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(inTabella ? 'Confermi l\'eliminazione?' : 'Annulla la proposta'),
        content: Text(
          inTabella
              ? 'L\'appuntamento del ${widget.appuntamento.soloData.formatItalia()} verrà rimosso.'
              : 'Questo appuntamento non è ancora stato salvato: è una proposta '
                  'del calendario. Verrà segnata come annullata e non comparirà '
                  'più tra le proposte.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(inTabella ? 'Elimina' : 'Annulla proposta'),
          ),
        ],
      ),
    );

    if (conferma != true || !mounted) return;

    try {
      if (inTabella) {
        await ref
            .read(calendarioRepositoryProvider)
            .delete(widget.appuntamento.id);
      } else {
        await ref.read(salvaAppuntamentoProvider)(
          widget.appuntamento.copyWith(stato: StatoCalendario.annullato),
        );
      }
      ref.invalidate(calendarioProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            inTabella ? 'Appuntamento eliminato' : 'Proposta annullata',
          ),
        ),
      );
      Navigator.of(context).pop();
    } on DataException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}
