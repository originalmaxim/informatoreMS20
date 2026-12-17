import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/filtri_storico_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_dettaglio_dialog.dart';
import 'package:informatoreMS20/presentation/widgets/compact_date_range_field.dart';
import 'package:informatoreMS20/presentation/widgets/triple_filter_row.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';

/// Criterio di ordinamento dello Storico, entrambi dal più recente.
enum OrdinamentoStorico {
  /// Per data dell'appuntamento (default).
  appuntamento,

  /// Per l'ultima scrittura della riga: `updatedAt` gestito dal database
  /// (INSERT e ogni UPDATE), con ripiego su `dataCreazione` e poi sulla data
  /// dell'appuntamento. Vedi `CalendarioAppuntamento.ultimaScrittura`.
  ultimaModifica,
}

/// Storico appuntamenti: elenco cronologico degli appuntamenti **conclusi**
/// (fatto / annullato) più, se accesi nel filtro Stato, **concordati e
/// confermati** ancora in corso, in forma di tabella compatta.
///
/// In alto: ricerca libera sul medico, poi l'intervallo date (di default gli
/// ultimi 30 giorni) e i filtri Distretto / Zona / Stato. Al centro una riga
/// per appuntamento — orario, medico, zona — con l'intestazione che cambia a
/// ogni giorno, pensata per scorrere un giornale di molte visite. Toccando una
/// riga si apre la finestra di dettaglio condivisa **in sola lettura**. In
/// fondo il totale: quanti effettuati, quanti annullati e quanti
/// concordati/confermati (una voce sola, etichetta "Prossimi" per stare su una
/// riga sola a 414px).
///
/// Filtri propri ([distrettiStoricoProvider] ecc.): una selezione qui non tocca
/// Pianifica né Gestisci.
class StoricoFullScreen extends ConsumerStatefulWidget {
  const StoricoFullScreen({super.key});

  @override
  ConsumerState<StoricoFullScreen> createState() => _StoricoFullScreenState();
}

class _StoricoFullScreenState extends ConsumerState<StoricoFullScreen> {
  /// Criterio di ordinamento della tabella. Entrambi **decrescenti** (dal più
  /// recente): lo storico si guarda all'indietro. Il default è la data
  /// dell'appuntamento; "ultima modifica" usa `ultimaScrittura`, cioè l'ultimo
  /// timestamp della riga (colonna `updatedAt`, scritta dal database sia
  /// all'inserimento sia a ogni modifica), utile per ritrovare l'ultimo
  /// lavoro fatto.
  OrdinamentoStorico _ordinamento = OrdinamentoStorico.appuntamento;

  /// Gli stati che lo storico può mostrare: i conclusi più concordato e
  /// confermato. "Proposto" è escluso: è generato in memoria dallo scheduler e
  /// non è mai una riga di tabella, quindi non c'è niente da storificare.
  static const _statiMostrabili = {
    StatoCalendario.fatto,
    StatoCalendario.annullato,
    StatoCalendario.concordato,
    StatoCalendario.confermato,
  };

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
        title: const TitoloPagina('Storico'),
        centerTitle: true,
        actions: [
          // Ordinamento: due sole chiavi, entrambe dal più recente. La
          // scelta è locale alla schermata (come ricerca e intervallo) e non
          // tocca altri filtri.
          PopupMenuButton<OrdinamentoStorico>(
            tooltip: 'Ordina',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _ordinamento,
            onSelected: (v) => setState(() => _ordinamento = v),
            itemBuilder: (context) => [
              CheckedPopupMenuItem(
                value: OrdinamentoStorico.appuntamento,
                checked: _ordinamento == OrdinamentoStorico.appuntamento,
                child: const Text('Data appuntamento'),
              ),
              CheckedPopupMenuItem(
                value: OrdinamentoStorico.ultimaModifica,
                checked: _ordinamento == OrdinamentoStorico.ultimaModifica,
                child: const Text('Data ultima modifica'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSearchBar(),
          // Tutto su una riga: ricerca sopra, poi Distretto / Zona / Stato e
          // l'intervallo date compatto in coda. Il campo data è il `trailing`
          // di `TripleFilterRow`, così la riga resta una sola.
          TripleFilterRow(
            mostraFiltroStati: true,
            mostraFiltroAsl: true,
            // Il filtro offre anche concordati e confermati (spenti di
            // default): lo storico li contiene, si chiederà di accenderli per
            // rivederli. "Proposto" no: non esiste in tabella.
            statiDisponibili: const [
              StatoCalendario.fatto,
              StatoCalendario.annullato,
              StatoCalendario.concordato,
              StatoCalendario.confermato,
            ],
            mostraFiltroAree: false,
            provider: FiltriProviders(
              asl: aslStoricoProvider,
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
    final distrettoByCodice = ref.watch(distrettoByCodiceProvider);
    final aslSelezionate = ref.watch(aslStoricoProvider);
    final distrettiSelezionati = ref.watch(distrettiStoricoProvider);
    final zoneSelezionate = ref.watch(zoneStoricoProvider);
    final statiSelezionati = ref.watch(statiStoricoProvider);

    return calendarioAsync.when(
      data: (tutti) {
        final filtrati = _filtra(
          tutti,
          medicoMap: medicoMap,
          fasciaById: fasciaById,
          distrettoByCodice: distrettoByCodice,
          aslSelezionate: aslSelezionate,
          distrettiSelezionati: distrettiSelezionati,
          zoneSelezionate: zoneSelezionate,
          statiSelezionati: statiSelezionati,
        );

        if (filtrati.isEmpty) {
          return _emptyState();
        }

        // Decrescente in entrambi i criteri: prima il più recente.
        // - `appuntamento`: `data` contiene giorno + ora, un confronto basta.
        // - `ultimaModifica`: l'ultimo timestamp della riga (`updatedAt`,
        //   scritto dal database); se manca (riga accodata e non ancora
        //   sincronizzata, import vecchi) si ripiega su `dataCreazione` e poi
        //   sulla data dell'appuntamento, così non finiscono in fondo per un
        //   campo nullo.
        final ordinati = List<CalendarioAppuntamento>.from(filtrati)
          ..sort(switch (_ordinamento) {
            OrdinamentoStorico.appuntamento =>
              (a, b) => b.data.compareTo(a.data),
            OrdinamentoStorico.ultimaModifica => (a, b) =>
                b.ultimaScrittura.compareTo(a.ultimaScrittura),
          });

        // Il giorno d'intestazione è quello del criterio attivo: ordinando per
        // ultima modifica, raggruppare per data appuntamento farebbe ricomparire
        // la stessa intestazione a pezzi sparsi.
        DateTime giornoDi(CalendarioAppuntamento app) =>
            _ordinamento == OrdinamentoStorico.appuntamento
                ? app.soloData
                : app.ultimaScrittura.dateOnly;

        // Una riga per appuntamento, preceduta dall'intestazione quando cambia
        // il giorno: una lista piatta (niente Card, niente margini) per stare
        // stretta come un giornale.
        final righe = <Widget>[];
        DateTime? giornoPrecedente;
        for (final app in ordinati) {
          final giorno = giornoDi(app);
          if (giornoPrecedente == null || giorno != giornoPrecedente) {
            righe.add(
              _IntestazioneGiorno(
                data: giorno,
                ultimaModifica:
                    _ordinamento == OrdinamentoStorico.ultimaModifica,
              ),
            );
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
              // Con l'ordinamento per ultima scrittura l'intestazione mostra il
              // giorno dell'ultimo timestamp, non quello della visita: senza la
              // data accanto all'ora, la data dell'appuntamento sparirebbe.
              mostraData: _ordinamento == OrdinamentoStorico.ultimaModifica,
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
    required Map<int, Distretto> distrettoByCodice,
    required Set<int> aslSelezionate,
    required Set<int> distrettiSelezionati,
    required Set<String> zoneSelezionate,
    required Set<StatoCalendario> statiSelezionati,
  }) {
    final inizio = _dataInizio.dateOnly;
    final fine = _dataFine.dateOnly;

    return tutti.where((a) {
      // Solo gli stati spuntati, e solo quelli offerti qui: oltre ai conclusi
      // ci sono concordato e confermato (mai "proposto", che non esiste in
      // tabella).
      if (!_statiMostrabili.contains(a.stato)) return false;
      if (!statiSelezionati.contains(a.stato)) return false;

      final giorno = a.soloData;
      if (giorno.isBefore(inizio) || giorno.isAfter(fine)) return false;

      final fascia = a.fasciaOrariaId != null
          ? fasciaById[a.fasciaOrariaId]
          : null;

      // ASL, Distretto e Zona della fascia dell'appuntamento (non della
      // principale del medico): è il luogo in cui la visita è avvenuta
      // davvero. La ASL si risolve dal distretto.
      if (aslSelezionate.isNotEmpty) {
        final distretto = fascia != null
            ? distrettoByCodice[fascia.distrettoId]
            : null;
        if (distretto == null ||
            !aslSelezionate.contains(distretto.codiceAsl)) {
          return false;
        }
      }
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
    final aslSelezionate = ref.watch(aslStoricoProvider);
    final distrettiSelezionati = ref.watch(distrettiStoricoProvider);
    final zoneSelezionate = ref.watch(zoneStoricoProvider);
    final medicoMap = ref.watch(medicoByIdProvider);
    final fasciaById = ref.watch(fasciaByIdProvider);
    final distrettoByCodice = ref.watch(distrettoByCodiceProvider);
    final calendarioAsync = ref.watch(calendarioProvider);

    var effettuati = 0;
    var annullati = 0;
    var concordati = 0; // concordati + confermati, un'unica voce
    final lista = calendarioAsync.valueOrNull;
    if (lista != null) {
      for (final a in _filtra(
        lista,
        medicoMap: medicoMap,
        fasciaById: fasciaById,
        distrettoByCodice: distrettoByCodice,
        aslSelezionate: aslSelezionate,
        distrettiSelezionati: distrettiSelezionati,
        zoneSelezionate: zoneSelezionate,
        statiSelezionati: statiSelezionati,
      )) {
        switch (a.stato) {
          case StatoCalendario.fatto:
            effettuati++;
          case StatoCalendario.annullato:
            annullati++;
          case StatoCalendario.concordato:
          case StatoCalendario.confermato:
            concordati++;
          case StatoCalendario.proposto:
            break; // mai mostrato
        }
      }
    }

    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: cs.surfaceContainerHighest,
      child: SafeArea(
        top: false,
        // `Wrap` invece di `Row`: a 360px le tre voci su una riga sola non
        // stanno, e andrebbero in overflow.
        child: Wrap(
          spacing: 24,
          runSpacing: 6,
          children: [
            _TotaleVoce(
              icona: Icons.check_circle_rounded,
              colore: Colors.green.shade700,
              etichetta: 'Effettuati',
              valore: effettuati,
              key: const Key('totale-effettuati'),
            ),
            _TotaleVoce(
              icona: Icons.cancel_rounded,
              colore: Colors.red.shade700,
              etichetta: 'Annullati',
              valore: annullati,
              key: const Key('totale-annullati'),
            ),
            _TotaleVoce(
              icona: Icons.handshake_rounded,
              colore: Colors.teal.shade700,
              // "Prossimi" invece di "Concordati/Confermati": l'etichetta
              // lunga non entra sulla stessa riga degli altri due totali a
              // 414px (iPhone 11).
              etichetta: 'Prossimi',
              valore: concordati,
              key: const Key('totale-concordati'),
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
  const _IntestazioneGiorno({
    required this.data,
    this.ultimaModifica = false,
  });

  final DateTime data;

  /// true quando si ordina per ultima scrittura: il giorno mostrato non è
  /// quello della visita ma quello dell'ultimo timestamp della riga, e
  /// l'etichetta lo dice ("Aggiornati il …") per non confondere le due date.
  /// "Aggiornati" e non "Inseriti": `updatedAt` cambia anche quando la riga
  /// viene solo ritoccata (es. segnata come effettuata).
  final bool ultimaModifica;

  String get _label {
    final oggi = DateTime.now().dateOnly;
    final ieri = oggi.subtract(const Duration(days: 1));
    if (ultimaModifica) {
      if (data.isSameDay(oggi)) return 'Aggiornati oggi';
      if (data.isSameDay(ieri)) return 'Aggiornati ieri';
      return 'Aggiornati il ${data.formatItalia()}';
    }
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
    this.mostraData = false,
  });

  final CalendarioAppuntamento app;
  final Medico? medico;
  final Zona? zona;
  final VoidCallback onTap;

  /// true con l'ordinamento per ultima scrittura: la colonna dell'ora
  /// mostra sotto, in piccolo, anche la data dell'appuntamento (gg/mm).
  final bool mostraData;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    // La stessa icona e lo stesso colore della voce di totale in fondo:
    // spunta = fatto, X = annullato, stretta di mano = concordato/confermato.
    // Così la legenda del totale vale anche riga per riga.
    final (icona, colore) = switch (app.stato) {
      StatoCalendario.fatto => (
          Icons.check_circle_rounded,
          Colors.green.shade700,
        ),
      StatoCalendario.annullato => (Icons.cancel_rounded, Colors.red.shade700),
      _ => (Icons.handshake_rounded, Colors.teal.shade700),
    };
    // Solo gli annullati si sbarrano: un appuntamento ancora in corso non è
    // "cancellato", è solo non concluso.
    final sbarra = app.stato == StatoCalendario.annullato;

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
            // Con `mostraData` la data della visita sta sotto, in piccolo:
            // l'intestazione in quel caso parla del giorno di registrazione.
            SizedBox(
              width: 48,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    app.oraFormattata,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: cs.onSurface,
                    ),
                  ),
                  if (mostraData)
                    Text(
                      app.soloData.formatGiornoMese(),
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
            ),
            // Icona di stato, la stessa del totale.
            Icon(icona, size: 16, color: colore),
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
                  color: sbarra ? cs.onSurfaceVariant : cs.onSurface,
                  decoration: sbarra ? TextDecoration.lineThrough : null,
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