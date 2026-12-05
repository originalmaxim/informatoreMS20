import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretti_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/providers/stati_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_selezionate_provider.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_riga.dart';
import 'package:informatoreMS20/presentation/widgets/triple_filter_row.dart';
import 'appuntamento_edit_screen.dart';
import 'package:uuid/uuid.dart';

/// Schermata per gestire gli appuntamenti concordati.
///
/// In alto la ricerca libera (medico, struttura, indirizzo, note), poi gli
/// stessi filtri di "Pianifica" — Distretti / Zone / Aree / Stato, dagli stessi
/// provider condivisi — e in più i chip dell'intervallo date, che qui restano
/// perché Gestisci lavora anche sul passato. La lista è raggruppata per giorno.
///
/// Rispetto a Pianifica, gli appuntamenti **proposti** non compaiono e non sono
/// nel combo del filtro stato: Gestisci lavora sugli appuntamenti della
/// tabella, le proposte dello scheduler si confermano da Pianifica.
class AppuntamentiConcordatiScreen extends ConsumerStatefulWidget {
  const AppuntamentiConcordatiScreen({super.key});

  @override
  ConsumerState<AppuntamentiConcordatiScreen> createState() =>
      _AppuntamentiConcordatiScreenState();
}

class _AppuntamentiConcordatiScreenState
    extends ConsumerState<AppuntamentiConcordatiScreen> {
  /// Stati offerti dal filtro di questa schermata. `proposto` è escluso in
  /// ogni caso, anche se il provider condiviso con Pianifica lo contiene:
  /// altrimenti la lista lo mostrerebbe (e "Applica" del dialog lo
  /// riproporrebbe). La lista base lo filtra a monte, così una selezione
  /// rimasta da Pianifica non lo fa ricomparire.
  static const List<StatoCalendario> _statiDisponibili = [
    StatoCalendario.confermato,
    StatoCalendario.concordato,
    StatoCalendario.fatto,
    StatoCalendario.annullato,
  ];

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  /// Filtro rapido per range date. Il default è "da oggi in avanti": senza una
  /// selezione esplicita dell'utente gli appuntamenti passati non entrano in
  /// lista.
  _DateRangePreset _rangePreset = _DateRangePreset.daOggi;

  /// Range personalizzato (usato quando _rangePreset == custom).
  (DateTime, DateTime)? _customRange;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Stato corrente dei filtri: serve per decidere se mostrare "Reset filtri"
    // nello stato vuoto, e per rimettere tutto a zero.
    final filtriAttivi =
        ref.watch(distrettiSelezionatiProvider).isNotEmpty ||
        ref.watch(zoneSelezionateProvider).isNotEmpty ||
        ref.watch(areeSelezionateProvider).isNotEmpty ||
        ref.watch(statiSelezionatiProvider).isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestisci'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'Intervallo date',
            onPressed: _showAdvancedFiltersDialog,
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Nuovo appuntamento',
            onPressed: _showAddDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSearchBar(),
          // Stessi filtri di "Pianifica": i provider sono condivisi tra le due
          // schermate, quindi una selezione fatta qui si ritrova là (e
          // viceversa). Il filtro stato però qui non offre `proposto`:
          // Gestisci lavora sugli appuntamenti della tabella, e per i proposti
          // bastano Pianifica (dove si confermano) e il "Nuovo appuntamento".
          TripleFilterRow(
            mostraFiltroStati: true,
            statiDisponibili: _statiDisponibili,
          ),
          _buildFilterRow(),
          const Divider(height: 1),
          Expanded(child: _buildGroupedList(filtriAttivi: filtriAttivi)),
        ],
      ),
    );
  }

  // ── Barra di ricerca ────────────────────────────────────────────────────
  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
        decoration: InputDecoration(
          hintText: 'Cerca medico, struttura, indirizzo...',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Pulisci',
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          filled: true,
          fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.primary,
              width: 1.5,
            ),
          ),
        ),
      ),
    );
  }

  // ── Riga di chip per il range rapido ───────────────────────────────────
  Widget _buildFilterRow() {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          _rangeChip(_DateRangePreset.daOggi, 'Da oggi'),
          _rangeChip(_DateRangePreset.today, 'Oggi'),
          _rangeChip(_DateRangePreset.week, 'Settimana'),
          _rangeChip(_DateRangePreset.month, 'Mese'),
          _rangeChip(_DateRangePreset.all, 'Tutto'),
          _rangeChip(_DateRangePreset.custom, _customChipLabel),
        ],
      ),
    );
  }

  /// Etichetta del chip dell'intervallo personalizzato: quando un range è
  /// applicato mostra le date scelte, così è chiaro su cosa si sta filtrando
  /// senza riaprire il dialog.
  String get _customChipLabel {
    final range = _customRange;
    if (range == null) return 'Intervallo…';
    return '${range.$1.formatGiornoMese()} → ${range.$2.formatGiornoMese()}';
  }

  Widget _rangeChip(_DateRangePreset value, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: ChoiceChip(
        label: Text(label),
        selected: _rangePreset == value,
        onSelected: (_) {
          if (value == _DateRangePreset.custom) {
            _showAdvancedFiltersDialog();
            return;
          }
          setState(() {
            _rangePreset = value;
            // "Intervallo…" conserva l'ultimo range applicato (finché è
            // completo): ritoccarlo non obbliga a ripassare dal dialog.
            if (value != _DateRangePreset.custom) _customRange = null;
          });
        },
      ),
    );
  }

  // ── Lista raggruppata per giorno ───────────────────────────────────────
  Widget _buildGroupedList({required bool filtriAttivi}) {
    final calendarioAsync = ref.watch(calendarioProvider);
    final mediciAsync = ref.watch(mediciProvider);
    final specialMap = ref.watch(specializzazioneByIdProvider);
    final fasceById = ref.watch(fasciaByIdProvider);
    final distrettoByCodice = ref.watch(distrettoByCodiceProvider);
    final fasciaPrincipaleMap = ref.watch(fasciaPrincipaleProvider);
    final zonaPerMedico = ref.watch(zonaPerMedicoProvider);
    final distrettoPerMedico = ref.watch(distrettoPerMedicoProvider);
    final distrettiSelezionati = ref.watch(distrettiSelezionatiProvider);
    final zoneSelezionate = ref.watch(zoneSelezionateProvider);
    final areeSelezionate = ref.watch(areeSelezionateProvider);
    final statiSelezionati = ref.watch(statiSelezionatiProvider);

    return calendarioAsync.when(
      data: (appuntamenti) {
        final filtrati = _filter(
          appuntamenti,
          distrettiSelezionati: distrettiSelezionati,
          zoneSelezionate: zoneSelezionate,
          areeSelezionate: areeSelezionate,
          statiSelezionati: statiSelezionati,
          fasciaPrincipaleMap: fasciaPrincipaleMap,
          zonaPerMedico: zonaPerMedico,
          distrettoPerMedico: distrettoPerMedico,
        );
        if (filtrati.isEmpty) {
          return _emptyState(filtriAttivi: filtriAttivi);
        }

        // Ordina per data crescente
        final ordinati = List<CalendarioAppuntamento>.from(filtrati)
          ..sort((a, b) => a.data.compareTo(b.data));

        // Raggruppa per giorno
        final gruppi = <DateTime, List<CalendarioAppuntamento>>{};
        for (final app in ordinati) {
          final key = app.soloData;
          gruppi.putIfAbsent(key, () => []).add(app);
        }
        final chiaviGiorni = gruppi.keys.toList()..sort();

        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 16),
          itemCount: chiaviGiorni.length,
          itemBuilder: (context, i) {
            final giorno = chiaviGiorni[i];
            final apps = gruppi[giorno]!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _DateHeader(date: giorno, count: apps.length),
                ...apps.map((app) {
                  final medico = mediciAsync.valueOrNull
                      ?.where((m) => m.id == app.medicoId)
                      .firstOrNull;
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
                    // L'eliminazione è offerta solo sugli appuntamenti salvati
                    // in tabella. I proposti non arrivano qui (la lista li
                    // esclude a monte), ma la guardia resta come difesa nel
                    // caso in cui `esisteSuServer` torni false per altri casi.
                    onDismiss:
                        app.esisteSuServer ? () => _confermaEliminazione(app) : null,
                  );
                }),
              ],
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Errore: $err')),
    );
  }

  Widget _emptyState({required bool filtriAttivi}) {
    // I filtri condivisi (distretti/zone/aree/stato) vivono nei provider, non
    // in questa schermata: azzerarli è l'unico modo per far riapparire le card.
    final mostraReset =
        _searchQuery.isNotEmpty ||
        _rangePreset != _DateRangePreset.daOggi ||
        filtriAttivi;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.event_busy_rounded, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(
            'Nessun appuntamento trovato',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: Colors.grey.shade600),
          ),
          if (mostraReset) ...[
            const SizedBox(height: 4),
            Text(
              'Prova a modificare i filtri',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: _resetFiltri,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reset filtri'),
            ),
          ],
        ],
      ),
    );
  }

  /// Azzera ricerca, intervallo date e i filtri condivisi con "Pianifica".
  void _resetFiltri() {
    setState(() {
      _searchController.clear();
      _searchQuery = '';
      _rangePreset = _DateRangePreset.daOggi;
      _customRange = null;
    });
    ref.read(distrettiSelezionatiProvider.notifier).clearAll();
    ref.read(zoneSelezionateProvider.notifier).clearAll();
    ref.read(areeSelezionateProvider.notifier).clearAll();
    ref.read(statiSelezionatiProvider.notifier).clearAll();
  }

  // ── Filtri ─────────────────────────────────────────────────────────────
  /// Stessi criteri di "Pianifica" (distretto/zona/area della fascia
  /// principale del medico, più lo stato), con in aggiunta il filtro intervallo
  /// date e la ricerca libera, che qui restano.
  List<CalendarioAppuntamento> _filter(
    List<CalendarioAppuntamento> tutti, {
    required Set<int> distrettiSelezionati,
    required Set<String> zoneSelezionate,
    required Set<String> areeSelezionate,
    required Set<StatoCalendario> statiSelezionati,
    required Map<String, FasciaOraria> fasciaPrincipaleMap,
    required Map<String, String> zonaPerMedico,
    required Map<String, Distretto> distrettoPerMedico,
  }) {
    Iterable<CalendarioAppuntamento> result = tutti;

    // I proposti non entrano in Gestisci: qui si gestiscono gli appuntamenti
    // della tabella (stato diverso da `proposto`), mentre le proposte dello
    // scheduler nascono in Pianifica e da "Nuovo appuntamento". Il filtro va
    // messo a monte, così una selezione di `proposto` rimasta dal provider
    // condiviso non li fa ricomparire.
    result = result.where((a) => a.stato != StatoCalendario.proposto);

    // Filtro stato: gli stessi provider di Pianifica. Set vuoto = nessun filtro
    // esplicito: qui però la lista base è già completa (in Pianifica il default
    // nasconde i conclusi), quindi l'assenza di selezione non nasconde nulla.
    if (statiSelezionati.isNotEmpty) {
      result = result.where((a) => statiSelezionati.contains(a.stato));
    }

    // Filtri anagrafici: se non c'è nessuna selezione si salta tutto il
    // lavoro di lookup (comportamento identico, solo più rapido).
    final hasFiltri =
        distrettiSelezionati.isNotEmpty ||
        zoneSelezionate.isNotEmpty ||
        areeSelezionate.isNotEmpty;
    if (hasFiltri) {
      result = result.where((a) {
        if (zoneSelezionate.isNotEmpty &&
            !zoneSelezionate.contains(zonaPerMedico[a.medicoId])) {
          return false;
        }
        if (distrettiSelezionati.isNotEmpty) {
          final distretto = distrettoPerMedico[a.medicoId];
          if (distretto == null ||
              !distrettiSelezionati.contains(distretto.codice)) {
            return false;
          }
        }
        if (areeSelezionate.isNotEmpty) {
          final idArea = fasciaPrincipaleMap[a.medicoId]?.idArea;
          if (idArea == null || !areeSelezionate.contains(idArea)) {
            return false;
          }
        }
        return true;
      });
    }

    // Filtro range rapido
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final (DateTime start, DateTime end) = switch (_rangePreset) {
      // Nessun limite in alto: il calendario generato arriva già solo a
      // `calendarioRangeProvider` (oggi → +90 giorni), quindi non serve un
      // finto-infinito che, con una data reale nel futuro, resta comunque
      // oltre qualunque appuntamento.
      _DateRangePreset.daOggi => (today, DateTime(2100)),
      _DateRangePreset.all => (DateTime(2000), DateTime(2100)),
      _DateRangePreset.today => (today, today),
      _DateRangePreset.week => (
        today.subtract(const Duration(days: 7)),
        today.add(const Duration(days: 7)),
      ),
      _DateRangePreset.month => (
        DateTime(today.year, today.month, 1),
        DateTime(today.year, today.month + 1, 0),
      ),
      // `_customRange` è sempre completo quando `custom` è attivo: il dialog
      // "Applica" è abilitato solo con entrambe le date. Il fallback evita
      // una lista vuota in caso di stato incoerente.
      _DateRangePreset.custom =>
        _customRange ?? (today, DateTime(2100)),
    };
    result = result.where((a) {
      final d = a.soloData;
      return !d.isBefore(start) && !d.isAfter(end);
    });

    // Filtro ricerca testo
    if (_searchQuery.isNotEmpty) {
      final mediciMap = ref.read(medicoByIdProvider);
      final fasceMap = ref.read(fasciaByIdProvider);
      result = result.where((app) {
        final medico = mediciMap[app.medicoId];
        final fascia = app.fasciaOrariaId != null
            ? fasceMap[app.fasciaOrariaId]
            : null;
        final haystack = [
          medico?.nome ?? '',
          medico?.telefono ?? '',
          fascia?.struttura ?? '',
          fascia?.indirizzo ?? '',
          app.note ?? '',
        ].join(' ').toLowerCase();
        return haystack.contains(_searchQuery);
      });
    }

    return result.toList();
  }

  /// Chiede conferma e cancella. Ritorna true solo se la cancellazione è stata
  /// confermata e portata a termine: lo swipe della riga usa questo valore per
  /// sapere se animare via la card.
  ///
  /// I proposti non sono righe in tabella (lo scheduler li genera in memoria
  /// ad ogni generazione): per loro la conferma lo dice chiaramente e la
  /// cancellazione non tocca il server.
  Future<bool> _confermaEliminazione(CalendarioAppuntamento app) async {
    final inTabella = app.esisteSuServer;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Elimina appuntamento'),
        content: Text(
          inTabella
              ? 'Eliminare l\'appuntamento del ${app.soloData.formatItalia()} alle ${app.oraFormattata}?'
              : 'Questo appuntamento non è ancora stato salvato: è una proposta '
                  'generata dal calendario, non una riga in tabella.\n\n'
                  'Toglierlo lo fa sparire da questo elenco; potrà ricomparire '
                  'alla prossima generazione del calendario se il giorno resta '
                  'libero. Continuare?',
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            inTabella
                ? 'Appuntamento eliminato'
                : 'Proposta rimossa dall\'elenco',
          ),
        ),
      );
      return true;
    } on DataException catch (e) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return false;
    }
  }

  // ── Dialog intervallo date personalizzato ──────────────────────────────
  Future<void> _showAdvancedFiltersDialog() async {
    DateTime? startDate = _customRange?.$1;
    DateTime? endDate = _customRange?.$2;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            // "Applica" si abilita solo quando entrambe le date sono state
            // scelte: prima, con una sola data (o nessuna), ricadeva in
            // silenzio su "Tutto" e sembrava che il filtro non funzionasse.
            final puoApplicare = startDate != null && endDate != null;

            return AlertDialog(
              title: const Text('Intervallo date'),
              content: SizedBox(
                // Larghezza esplicita: i due campi affiancati in un dialog
                // che si dimensiona sul contenuto si riducevano a pochi pixel
                // e la scritta "Seleziona" andava a capo lettera per lettera.
                width: 280,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Range date personalizzato',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 12),
                    // In colonna e non in riga: ogni campo prende tutta la
                    // larghezza e la data resta su una riga sola.
                    _DateField(
                      label: 'Da',
                      value: startDate,
                      onPick: (picked) =>
                          setStateDialog(() => startDate = picked),
                    ),
                    const SizedBox(height: 12),
                    _DateField(
                      label: 'A',
                      value: endDate,
                      onPick: (picked) =>
                          setStateDialog(() => endDate = picked),
                    ),
                    if (!puoApplicare) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Seleziona entrambe le date per applicare il filtro.',
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    setState(() {
                      _customRange = null;
                      _rangePreset = _DateRangePreset.daOggi;
                    });
                    Navigator.pop(ctx);
                  },
                  child: const Text('Reset'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Annulla'),
                ),
                FilledButton(
                  // Disabilitato finché il range non è completo: nessun
                  // fallback silenzioso su "Tutto".
                  onPressed: !puoApplicare
                      ? null
                      : () {
                          setState(() {
                            _customRange = (startDate!, endDate!);
                            _rangePreset = _DateRangePreset.custom;
                          });
                          Navigator.pop(ctx);
                        },
                  child: const Text('Applica'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ── Dialog nuovo appuntamento ──────────────────────────────────────────
  Future<void> _showAddDialog() async {
    final mediciAsync = ref.read(mediciProvider);

    String? selectedMedicoId;
    String? selectedFasciaId;
    DateTime? selectedDate;
    TimeOfDay? selectedTime;
    Medico? selectedMedico;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            final fasceAsync = selectedMedicoId != null
                ? ref.watch(fasceOrarieMedicoProvider(selectedMedicoId!))
                : const AsyncData(<FasciaOraria>[]);

            return AlertDialog(
              title: const Text('Nuovo appuntamento'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 480,
                  maxHeight: 520,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Selezione medico
                      mediciAsync.when(
                        data: (medici) => _MedicoPicker(
                          selected: selectedMedico,
                          medici: medici,
                          onPick: (m) => setStateDialog(() {
                            selectedMedico = m;
                            selectedMedicoId = m.id;
                            selectedFasciaId = null;
                          }),
                          onClear: () => setStateDialog(() {
                            selectedMedico = null;
                            selectedMedicoId = null;
                            selectedFasciaId = null;
                          }),
                        ),
                        loading: () => const LinearProgressIndicator(),
                        error: (_, _) =>
                            const Text('Errore caricamento medici'),
                      ),

                      const SizedBox(height: 16),

                      // ── Selezione fascia (obbligatoria)
                      if (selectedMedicoId != null) ...[
                        fasceAsync.when(
                          data: (fasce) {
                            if (fasce.isEmpty) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Text(
                                  'Nessuna fascia oraria per questo medico. Aggiungi almeno una fascia nell\'anagrafica del medico.',
                                  style: TextStyle(
                                    color: Colors.red.shade700,
                                    fontSize: 13,
                                  ),
                                ),
                              );
                            }
                            return DropdownButtonFormField<String>(
                              initialValue: selectedFasciaId,
                              isExpanded: true,
                              // Le voci del menu sono su due righe, ma il
                              // campo chiuso ha l'altezza di UNA riga: senza
                              // `selectedItemBuilder` la stessa Column viene
                              // usata anche lì e trabocca. Nel campo si mostra
                              // una riga sola, nel menu entrambe.
                              itemHeight: null,
                              selectedItemBuilder: (context) => fasce
                                  .map(
                                    (f) => Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        '${f.inizio.formatTime()} – ${f.fine.formatTime()}${f.nr == 0 ? " (principale)" : ""}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                              decoration: const InputDecoration(
                                labelText: 'Fascia oraria *',
                                helperText:
                                    'Obbligatoria: serve per identificare struttura e indirizzo',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.schedule_rounded),
                              ),
                              items: fasce
                                  .map(
                                    (f) => DropdownMenuItem<String>(
                                      value: f.id,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '${f.inizio.formatTime()} – ${f.fine.formatTime()}${f.nr == 0 ? " (principale)" : ""}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          if ((f.struttura != null &&
                                                  f.struttura!.isNotEmpty) ||
                                              (f.indirizzo != null &&
                                                  f.indirizzo!.isNotEmpty))
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 2,
                                              ),
                                              child: Text(
                                                [
                                                  if (f.struttura != null &&
                                                      f.struttura!.isNotEmpty)
                                                    f.struttura!,
                                                  if (f.indirizzo != null &&
                                                      f.indirizzo!.isNotEmpty)
                                                    f.indirizzo!,
                                                ].join(' — '),
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey.shade700,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (v) =>
                                  setStateDialog(() => selectedFasciaId = v),
                              validator: (v) => v == null
                                  ? 'Seleziona la fascia oraria (struttura/indirizzo)'
                                  : null,
                            );
                          },
                          loading: () => const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: LinearProgressIndicator(),
                          ),
                          error: (_, _) => const SizedBox.shrink(),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // ── Data
                      _DateField(
                        label: 'Data',
                        value: selectedDate,
                        onPick: (picked) =>
                            setStateDialog(() => selectedDate = picked),
                      ),

                      const SizedBox(height: 16),

                      // ── Orario
                      InkWell(
                        onTap: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime:
                                selectedTime ??
                                const TimeOfDay(hour: 9, minute: 0),
                          );
                          if (picked != null) {
                            setStateDialog(() => selectedTime = picked);
                          }
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Orario',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.access_time_rounded),
                          ),
                          child: Text(
                            selectedTime?.formatTime() ?? 'Seleziona',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Annulla'),
                ),
                FilledButton.icon(
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Salva'),
                  onPressed: () async {
                    if (selectedMedico == null || selectedDate == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Seleziona medico e data'),
                        ),
                      );
                      return;
                    }
                    if (selectedFasciaId == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Seleziona la fascia oraria: è obbligatoria per identificare struttura e indirizzo',
                          ),
                        ),
                      );
                      return;
                    }
                    final dateTime = DateTime(
                      selectedDate!.year,
                      selectedDate!.month,
                      selectedDate!.day,
                      selectedTime?.hour ?? 9,
                      selectedTime?.minute ?? 0,
                    );
                    // Recupero la fascia selezionata per derivare anche il numero progressivo (backward compat)
                    final fasceMedico =
                        ref
                            .read(fasceOrarieMedicoProvider(selectedMedico!.id))
                            .valueOrNull ??
                        [];
                    final fasciaSelezionata = fasceMedico.firstWhere(
                      (f) => f.id == selectedFasciaId,
                      orElse: () => fasceMedico.isNotEmpty
                          ? fasceMedico.first
                          : const FasciaOraria(
                              idMedico: '',
                              nr: 0,
                              minutiInizio: 0,
                              minutiFine: 0,
                              distrettoId: 0,
                              zonaId: '',
                            ),
                    );
                    try {
                      final result = await ref.read(salvaAppuntamentoProvider)(
                        CalendarioAppuntamento(
                          id: const Uuid().v4(),
                          medicoId: selectedMedico!.id,
                          data: dateTime,
                          stato: StatoCalendario.concordato,
                          dataCreazione: DateTime.now(),
                          fasciaOrariaId:
                              selectedFasciaId, // <-- ID della fascia salvato
                          fasciaNumero: fasciaSelezionata
                              .nr, // sempre `nr` (0 = principale)
                        ),
                      );
                      if (ctx.mounted) {
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text(
                              result.synced
                                  ? 'Appuntamento aggiunto'
                                  : 'Appuntamento salvato. In attesa di connessione per sincronizzare.',
                            ),
                          ),
                        );
                      }
                    } on DataException catch (e) {
                      if (!ctx.mounted) return;
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text(e.message),
                          backgroundColor: Theme.of(ctx).colorScheme.error,
                        ),
                      );
                    }
                  },
                ),
              ],
            );
          },
        );
      },
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Helpers riusabili
// ────────────────────────────────────────────────────────────────────────────

enum _DateRangePreset {
  /// Default: da oggi in avanti, nessun limite in alto.
  daOggi,
  all,
  today,
  week,
  month,
  custom,
}

class _DateHeader extends StatelessWidget {
  final DateTime date;
  final int count;

  const _DateHeader({required this.date, required this.count});

  String get _label {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final tomorrow = today.add(const Duration(days: 1));
    if (date.isAtSameMomentAs(today)) return 'Oggi';
    if (date.isAtSameMomentAs(yesterday)) return 'Ieri';
    if (date.isAtSameMomentAs(tomorrow)) return 'Domani';
    return '${_giornoSettimanaLabel(date.weekday)}, ${date.formatItalia()}';
  }

  static String _giornoSettimanaLabel(int weekday) {
    return switch (weekday) {
      DateTime.monday => 'Lunedì',
      DateTime.tuesday => 'Martedì',
      DateTime.wednesday => 'Mercoledì',
      DateTime.thursday => 'Giovedì',
      DateTime.friday => 'Venerdì',
      DateTime.saturday => 'Sabato',
      DateTime.sunday => 'Domenica',
      _ => '',
    };
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      // Header di giorno compatto: separa i gruppi senza rubare righe.
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
              color: cs.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _label,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                color: cs.onPrimaryContainer,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  final String label;
  final DateTime? value;

  /// `null` significa "campo svuotato" (icona ×): l'azzeramento passa dallo
  /// stesso canale della scelta, così non serve una data sentinella.
  final ValueChanged<DateTime?> onPick;

  const _DateField({
    required this.label,
    required this.value,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: value ?? DateTime.now(),
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (picked != null) onPick(picked);
      },
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          prefixIcon: const Icon(Icons.calendar_today_rounded),
          suffixIcon: value != null
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  tooltip: 'Svuota',
                  onPressed: () => onPick(null),
                )
              : const Icon(Icons.arrow_drop_down_rounded),
        ),
        child: Text(
          value == null ? 'Seleziona data' : value!.formatItalia(),
          // Mai a capo dentro il campo: era il modo in cui "Seleziona"
          // finiva scritto in verticale.
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _MedicoPicker extends StatefulWidget {
  final Medico? selected;
  final List<Medico> medici;
  final ValueChanged<Medico> onPick;
  final VoidCallback onClear;

  const _MedicoPicker({
    required this.selected,
    required this.medici,
    required this.onPick,
    required this.onClear,
  });

  @override
  State<_MedicoPicker> createState() => _MedicoPickerState();
}

class _MedicoPickerState extends State<_MedicoPicker> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openPicker(BuildContext context) async {
    final picked = await showDialog<Medico>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            final filtered = _query.isEmpty
                ? widget.medici
                : widget.medici
                      .where(
                        (m) => m.nomeCompleto.toLowerCase().contains(
                          _query.toLowerCase(),
                        ),
                      )
                      .toList();
            return AlertDialog(
              title: const Text('Seleziona medico'),
              content: SizedBox(
                width: 360,
                height: 480,
                child: Column(
                  children: [
                    TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        hintText: 'Cerca...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        filled: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onChanged: (v) => setStateDialog(() => _query = v),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(child: Text('Nessun medico'))
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (_, i) {
                                final m = filtered[i];
                                return ListTile(
                                  leading: const CircleAvatar(
                                    child: Icon(Icons.person_rounded, size: 18),
                                  ),
                                  title: Text(m.nomeCompleto),
                                  onTap: () => Navigator.pop(ctx, m),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Chiudi'),
                ),
              ],
            );
          },
        );
      },
    );

    if (picked != null) widget.onPick(picked);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => _openPicker(context),
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Medico',
          border: const OutlineInputBorder(),
          prefixIcon: const Icon(Icons.person_search_rounded),
          suffixIcon: widget.selected != null
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: widget.onClear,
                )
              : const Icon(Icons.arrow_drop_down_rounded),
        ),
        child: Text(
          widget.selected?.nomeCompleto ?? 'Seleziona medico',
          style: TextStyle(
            color: widget.selected != null ? cs.onSurface : cs.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
