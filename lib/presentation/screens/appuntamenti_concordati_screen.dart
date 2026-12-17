import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/asl_selezionate_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretti_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/providers/stati_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_selezionate_provider.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_dettaglio_dialog.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_riga.dart';
import 'package:informatoreMS20/presentation/widgets/date_field.dart';
import 'package:informatoreMS20/presentation/widgets/nuovo_appuntamento_dialog.dart';
import 'package:informatoreMS20/presentation/widgets/triple_filter_row.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';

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
        ref.watch(aslSelezionateProvider).isNotEmpty ||
        ref.watch(distrettiSelezionatiProvider).isNotEmpty ||
        ref.watch(zoneSelezionateProvider).isNotEmpty ||
        ref.watch(areeSelezionateProvider).isNotEmpty ||
        ref.watch(statiSelezionatiProvider).isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('Gestisci'),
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
            mostraFiltroAsl: true,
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
    final zonaById = ref.watch(zonaByIdProvider);
    final fasciaPrincipaleMap = ref.watch(fasciaPrincipaleProvider);
    final zonaPerMedico = ref.watch(zonaPerMedicoProvider);
    final distrettoPerMedico = ref.watch(distrettoPerMedicoProvider);
    final aslSelezionate = ref.watch(aslSelezionateProvider);
    final distrettiSelezionati = ref.watch(distrettiSelezionatiProvider);
    final zoneSelezionate = ref.watch(zoneSelezionateProvider);
    final areeSelezionate = ref.watch(areeSelezionateProvider);
    final statiSelezionati = ref.watch(statiSelezionatiProvider);

    return calendarioAsync.when(
      data: (appuntamenti) {
        final filtrati = _filter(
          appuntamenti,
          aslSelezionate: aslSelezionate,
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
                    zona: fascia != null ? zonaById[fascia.zonaId]?.nome : null,
                    onTap: () => _apriDettaglio(app),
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
    ref.read(aslSelezionateProvider.notifier).clearAll();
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
    required Set<int> aslSelezionate,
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
        aslSelezionate.isNotEmpty ||
        distrettiSelezionati.isNotEmpty ||
        zoneSelezionate.isNotEmpty ||
        areeSelezionate.isNotEmpty;
    if (hasFiltri) {
      result = result.where((a) {
        if (aslSelezionate.isNotEmpty) {
          final distretto = distrettoPerMedico[a.medicoId];
          if (distretto == null ||
              !aslSelezionate.contains(distretto.codiceAsl)) {
            return false;
          }
        }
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

  /// Apre la finestra di dettaglio condivisa (vedi
  /// `widgets/appuntamento_dettaglio_dialog.dart`), la stessa che si apre da
  /// Pianifica e dal "Nuovo appuntamento".
  ///
  /// Lo stato non cambia con "Conferma" (`statoSuConferma: null`): qui
  /// l'appuntamento è già in tabella, e il tasto serve a salvare le modifiche.
  /// Restano attive "Annulla appuntamento" ed "Effettuato", che in Pianifica
  /// hanno gli stessi comportamenti (archivia/sposta, prefissa la visita).
  Future<void> _apriDettaglio(CalendarioAppuntamento app) async {
    final medico = ref
        .read(mediciProvider)
        .valueOrNull
        ?.where((m) => m.id == app.medicoId)
        .firstOrNull;
    // Senza l'anagrafica il medico si può comunque cambiare data, ora e
    // annotazioni; la finestra mostrerebbe solo "Medico sconosciuto".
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
                    DateField(
                      label: 'Da',
                      value: startDate,
                      onPick: (picked) =>
                          setStateDialog(() => startDate = picked),
                    ),
                    const SizedBox(height: 12),
                    DateField(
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
  // Il dialog è condiviso con il Calendario, che lo apre con la data del
  // giorno già compilata: vedi widgets/nuovo_appuntamento_dialog.dart.
  Future<void> _showAddDialog() => mostraNuovoAppuntamentoDialog(context, ref);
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

