import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/filtri_storico_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_dettaglio_dialog.dart';
import 'package:informatoreMS20/presentation/widgets/compact_date_range_field.dart';
import 'package:informatoreMS20/presentation/widgets/triple_filter_row.dart';

/// Storico appuntamenti: elenco cronologico degli appuntamenti **conclusi**
/// (fatto / annullato) in forma di tabella compatta.
///
/// In alto: ricerca libera sul medico, poi l'intervallo date (di default gli
/// ultimi 30 giorni) e i filtri Distretto / Zona / Stato. Al centro una riga
/// per appuntamento — orario, medico, zona — con l'intestazione che cambia a
/// ogni giorno, pensata per scorrere un giornale di molte visite. Toccando una
/// riga si apre la finestra di dettaglio condivisa **in sola lettura**. In
/// fondo il totale: quanti effettuati e quanti annullati.
///
/// Filtri propri ([distrettiStoricoProvider] ecc.): una selezione qui non tocca
/// Pianifica né Gestisci.
class StoricoFullScreen extends ConsumerStatefulWidget {
  const StoricoFullScreen({super.key});

  @override
  ConsumerState<StoricoFullScreen> createState() => _StoricoFullScreenState();
}

class _StoricoFullScreenState extends ConsumerState<StoricoFullScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  /// Intervallo date. Il default sono gli ultimi 30 giorni: lo storico guarda
  /// indietro, non avanti.
  late DateTime _dataInizio;
  late DateTime _dataFine;

  @override
  void initState() {
    super.initState();
    final oggi = DateTime.now().dateOnly;
    _dataFine = oggi;
    _dataInizio = oggi.subtract(const Duration(days: 29));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Storico Appuntamenti'),
        centerTitle: true,
      ),
      body: Column(
        children: [
          _buildSearchBar(),
          // Tutto su una riga: ricerca sopra, poi Distretto / Zona / Stato e
          // l'intervallo date compatto in coda. Il campo data è il `trailing`
          // di `TripleFilterRow`, così la riga resta una sola.
          TripleFilterRow(
            mostraFiltroStati: true,
            // Lo storico mostra solo conclusi: offrire "proposto",
            // "confermato" o "concordato" sarebbe un filtro che svuota sempre
            // la lista.
            statiDisponibili: const [
              StatoCalendario.fatto,
              StatoCalendario.annullato,
            ],
            mostraFiltroAree: false,
            provider: FiltriProviders(
              distretti: distrettiStoricoProvider,
              zone: zoneStoricoProvider,
              aree: areeStoricoProvider,
              stati: statiStoricoProvider,
            ),
            trailing: CompactDateRangeField(
              dataInizio: _dataInizio,
              dataFine: _dataFine,
              onChanged: (inizio, fine) => setState(() {
                _dataInizio = inizio;
                _dataFine = fine;
              }),
            ),
          ),
          const Divider(height: 1),
          Expanded(child: _buildTabella()),
          const Divider(height: 1),
          _buildTotale(),
        ],
      ),
    );
  }

  // ── Ricerca ─────────────────────────────────────────────────────────────
  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
        decoration: InputDecoration(
          hintText: 'Cerca medico...',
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

  // ── Tabella ─────────────────────────────────────────────────────────────
  Widget _buildTabella() {
    final calendarioAsync = ref.watch(calendarioProvider);
    final medicoMap = ref.watch(medicoByIdProvider);
    final fasciaById = ref.watch(fasciaByIdProvider);
    final zonaById = ref.watch(zonaByIdProvider);
    final distrettiSelezionati = ref.watch(distrettiStoricoProvider);
    final zoneSelezionate = ref.watch(zoneStoricoProvider);
    final statiSelezionati = ref.watch(statiStoricoProvider);

    return calendarioAsync.when(
      data: (tutti) {
        final filtrati = _filtra(
          tutti,
          medicoMap: medicoMap,
          fasciaById: fasciaById,
          distrettiSelezionati: distrettiSelezionati,
          zoneSelezionate: zoneSelezionate,
          statiSelezionati: statiSelezionati,
        );

        if (filtrati.isEmpty) {
          return _emptyState();
        }

        // Cronologico: prima il giorno, poi l'ora. `CalendarioAppuntamento.data`
        // contiene già giorno + ora, quindi un solo confronto basta.
        final ordinati = List<CalendarioAppuntamento>.from(filtrati)
          ..sort((a, b) => a.data.compareTo(b.data));

        // Una riga per appuntamento, preceduta dall'intestazione quando cambia
        // il giorno: una lista piatta (niente Card, niente margini) per stare
        // stretta come un giornale.
        final righe = <Widget>[];
        DateTime? giornoPrecedente;
        for (final app in ordinati) {
          final giorno = app.soloData;
          if (giornoPrecedente == null || giorno != giornoPrecedente) {
            righe.add(_IntestazioneGiorno(data: giorno));
            giornoPrecedente = giorno;
          }
          final fascia = app.fasciaOrariaId != null
              ? fasciaById[app.fasciaOrariaId]
              : null;
          final zona = fascia != null ? zonaById[fascia.zonaId] : null;
          righe.add(
            _RigaStorico(
              app: app,
              medico: medicoMap[app.medicoId],
              zona: zona,
              onTap: () => _apriDettaglio(
                app,
                medicoMap[app.medicoId],
              ),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 8),
          itemCount: righe.length,
          itemBuilder: (context, i) => righe[i],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Errore: $err')),
    );
  }

  List<CalendarioAppuntamento> _filtra(
    List<CalendarioAppuntamento> tutti, {
    required Map<String, Medico> medicoMap,
    required Map<String, FasciaOraria> fasciaById,
    required Set<int> distrettiSelezionati,
    required Set<String> zoneSelezionate,
    required Set<StatoCalendario> statiSelezionati,
  }) {
    final inizio = _dataInizio.dateOnly;
    final fine = _dataFine.dateOnly;

    return tutti.where((a) {
      // Solo conclusi, e solo quelli spuntati (di default entrambi).
      if (a.stato != StatoCalendario.fatto &&
          a.stato != StatoCalendario.annullato) {
        return false;
      }
      if (!statiSelezionati.contains(a.stato)) return false;

      final giorno = a.soloData;
      if (giorno.isBefore(inizio) || giorno.isAfter(fine)) return false;

      final fascia = a.fasciaOrariaId != null
          ? fasciaById[a.fasciaOrariaId]
          : null;

      // Distretto e Zona della fascia dell'appuntamento (non della principale
      // del medico): è il luogo in cui la visita è avvenuta davvero.
      if (distrettiSelezionati.isNotEmpty) {
        if (fascia == null ||
            !distrettiSelezionati.contains(fascia.distrettoId)) {
          return false;
        }
      }
      if (zoneSelezionate.isNotEmpty) {
        if (fascia == null || !zoneSelezionate.contains(fascia.zonaId)) {
          return false;
        }
      }

      if (_searchQuery.isNotEmpty) {
        final medico = medicoMap[a.medicoId];
        final haystack = [
          medico?.nome ?? '',
          medico?.telefono ?? '',
          fascia?.struttura ?? '',
          fascia?.indirizzo ?? '',
        ].join(' ').toLowerCase();
        if (!haystack.contains(_searchQuery)) return false;
      }

      return true;
    }).toList();
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.history_outlined, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          Text(
            'Nessun appuntamento nello storico',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.grey.shade500,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            'Prova a cambiare intervallo o filtri',
            style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
          ),
        ],
      ),
    );
  }

  // ── Totale ──────────────────────────────────────────────────────────────
  /// Conta gli appuntamenti **filtrati** (quelli mostrati in tabella), non
  /// tutto lo storico: il numero deve corrispondere alle righe sopra.
  Widget _buildTotale() {
    final statiSelezionati = ref.watch(statiStoricoProvider);
    final distrettiSelezionati = ref.watch(distrettiStoricoProvider);
    final zoneSelezionate = ref.watch(zoneStoricoProvider);
    final medicoMap = ref.watch(medicoByIdProvider);
    final fasciaById = ref.watch(fasciaByIdProvider);
    final calendarioAsync = ref.watch(calendarioProvider);

    var effettuati = 0;
    var annullati = 0;
    final lista = calendarioAsync.valueOrNull;
    if (lista != null) {
      for (final a in _filtra(
        lista,
        medicoMap: medicoMap,
        fasciaById: fasciaById,
        distrettiSelezionati: distrettiSelezionati,
        zoneSelezionate: zoneSelezionate,
        statiSelezionati: statiSelezionati,
      )) {
        if (a.stato == StatoCalendario.fatto) {
          effettuati++;
        } else {
          annullati++;
        }
      }
    }

    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: cs.surfaceContainerHighest,
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            _TotaleVoce(
              icona: Icons.check_circle_rounded,
              colore: Colors.green.shade700,
              etichetta: 'Effettuati',
              valore: effettuati,
              key: const Key('totale-effettuati'),
            ),
            const SizedBox(width: 24),
            _TotaleVoce(
              icona: Icons.cancel_rounded,
              colore: Colors.red.shade700,
              etichetta: 'Annullati',
              valore: annullati,
              key: const Key('totale-annullati'),
            ),
          ],
        ),
      ),
    );
  }

  // ── Dettaglio in sola lettura ───────────────────────────────────────────
  /// Apre la finestra di dettaglio condivisa con Gestisci, ma **in sola
  /// lettura**: `solaLettura` spegne "Conferma", "Annulla appuntamento" ed
  /// "Effettuato" e rende i campi non modificabili.
  Future<void> _apriDettaglio(CalendarioAppuntamento app, Medico? medico) async {
    await mostraAppuntamentoDettaglio(
      context,
      ref,
      app: app,
      medico: medico,
      statico: true,
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Pezzi della tabella
// ────────────────────────────────────────────────────────────────────────────

/// Intestazione di cambio giorno: fascia piena, alta una riga.
class _IntestazioneGiorno extends StatelessWidget {
  const _IntestazioneGiorno({required this.data});

  final DateTime data;

  String get _label {
    final oggi = DateTime.now().dateOnly;
    final ieri = oggi.subtract(const Duration(days: 1));
    if (data.isSameDay(oggi)) return 'Oggi';
    if (data.isSameDay(ieri)) return 'Ieri';
    return '${_giornoSettimana(data.weekday)} ${data.formatItalia()}';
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: cs.primaryContainer.withValues(alpha: 0.5),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Text(
        _label,
        style: TextStyle(
          color: cs.onPrimaryContainer,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

/// Una riga della tabella: orario, medico, zona. Niente Card e margini, per
/// stare stretta e lasciarne vedere molte.
class _RigaStorico extends StatelessWidget {
  const _RigaStorico({
    required this.app,
    required this.medico,
    required this.zona,
    required this.onTap,
  });

  final CalendarioAppuntamento app;
  final Medico? medico;
  final Zona? zona;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fatto = app.stato == StatoCalendario.fatto;
    final colore = fatto ? Colors.green.shade700 : Colors.red.shade700;

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: cs.outlineVariant, width: 0.5),
          ),
        ),
        child: Row(
          children: [
            // Orario: larghezza fissa, così le colonne restano allineate.
            SizedBox(
              width: 48,
              child: Text(
                app.oraFormattata,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: cs.onSurface,
                ),
              ),
            ),
            // Pallino di stato: verde fatto, rosso annullato.
            Icon(Icons.circle, size: 7, color: colore),
            const SizedBox(width: 10),
            // Medico: colonna larga.
            Expanded(
              flex: 3,
              child: Text(
                medico?.nomeCompleto ?? 'Medico sconosciuto',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  color: fatto ? cs.onSurface : cs.onSurfaceVariant,
                  decoration: fatto ? null : TextDecoration.lineThrough,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // Zona: colonna più stretta, in tono attenuato.
            Expanded(
              flex: 2,
              child: Text(
                zona?.nome ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Una voce del totale in fondo ("Effettuati 12", "Annullati 3").
class _TotaleVoce extends StatelessWidget {
  const _TotaleVoce({
    super.key,
    required this.icona,
    required this.colore,
    required this.etichetta,
    required this.valore,
  });

  final IconData icona;
  final Color colore;
  final String etichetta;
  final int valore;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icona, size: 18, color: colore),
        const SizedBox(width: 6),
        Text(
          etichetta,
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '$valore',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: colore,
          ),
        ),
      ],
    );
  }
}