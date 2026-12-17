import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/extensions/specializzazione_extension.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretti_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_selezionate_provider.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/asl_selezionate_provider.dart';
import 'package:informatoreMS20/presentation/widgets/triple_filter_row.dart';
import 'medico_edit_screen.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';

enum OrdinamentoMedico { alfabetico, prossimaVisita, distretto }

final ordinamentoMedicoProvider = StateProvider<OrdinamentoMedico>((ref) => OrdinamentoMedico.alfabetico);

/// true = nell'elenco Medici si vedono anche i medici disattivati.
///
/// Di base sono nascosti: la scheda Medici è l'unico posto dove si possono
/// vedere e modificare, e serve un gesto esplicito per farlo. Il flag è un
/// provider (non `setState`) così resta com'è passando tra le schermate.
final mostraMediciDisattivatiProvider = StateProvider<bool>((ref) => false);

class MediciListScreen extends ConsumerStatefulWidget {
  const MediciListScreen({super.key});

  @override
  ConsumerState<MediciListScreen> createState() => _MediciListScreenState();
}

class _MediciListScreenState extends ConsumerState<MediciListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mediciAsync = ref.watch(mediciProvider);
    final ordinamento = ref.watch(ordinamentoMedicoProvider);
    final mostraDisattivati = ref.watch(mostraMediciDisattivatiProvider);
    // Mappe memoizzate: calcolate una volta per render, condivise
    // tra ricerca, ordinamento, filtro e costruzione dei tile.
    final zonaPerMedico = ref.watch(zonaPerMedicoProvider);
    final distrettoPerMedico = ref.watch(distrettoPerMedicoProvider);
    final zoneMap = ref.watch(zonaByIdProvider);
    final prossimeVisite = ref.watch(prossimeVisiteProvider);

    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('Medici'),
        centerTitle: true,
        actions: [
          PopupMenuButton<OrdinamentoMedico>(
            icon: const Icon(Icons.sort),
            onSelected: (value) {
              ref.read(ordinamentoMedicoProvider.notifier).state = value;
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: OrdinamentoMedico.alfabetico,
                child: Text('Ordine alfabetico'),
              ),
              const PopupMenuItem(
                value: OrdinamentoMedico.prossimaVisita,
                child: Text('Per prossima visita'),
              ),
              const PopupMenuItem(
                value: OrdinamentoMedico.distretto,
                child: Text('Per distretto'),
              ),
            ],
          ),
          IconButton(
            icon: Icon(
              mostraDisattivati
                  ? Icons.visibility_off
                  : Icons.visibility_off_outlined,
            ),
            tooltip: mostraDisattivati
                ? 'Nascondi i medici disattivati'
                : 'Mostra anche i medici disattivati',
            onPressed: () => ref
                .read(mostraMediciDisattivatiProvider.notifier)
                .update((v) => !v),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const MedicoEditScreen()),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Barra di ricerca
          _buildSearchBar(),
          // Filtri ASL / distretto / zona / area (provider condivisi)
          const TripleFilterRow(mostraFiltroAsl: true),
          const Divider(height: 1),
          // Lista medici
          Expanded(
            child: mediciAsync.when(
              data: (medici) {
                final mediciFiltrati = _filtraMedici(medici);

                if (mediciFiltrati.isEmpty) {
                  return _emptyState(context);
                }

                final mediciOrdinati = _ordinaMedici(
                  mediciFiltrati,
                  distrettoPerMedico,
                  zonaPerMedico,
                  prossimeVisite,
                  ordinamento,
                  zoneMap,
                );

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: mediciOrdinati.length,
                  itemBuilder: (context, index) {
                    final medico = mediciOrdinati[index];
                    return _buildMedicoTile(context, medico, ref);
                  },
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

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
        decoration: InputDecoration(
          hintText: 'Cerca medico, indirizzo, zona, area, telefono...',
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
            borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5),
          ),
        ),
      ),
    );
  }

  /// Filtra i medici in base a ricerca, ASL, distretti, zone e aree.
  List<Medico> _filtraMedici(List<Medico> medici) {
    final aslSelezionate = ref.watch(aslSelezionateProvider);
    final distrettiSelezionati = ref.watch(distrettiSelezionatiProvider);
    final zoneSelezionate = ref.watch(zoneSelezionateProvider);
    final areeSelezionate = ref.watch(areeSelezionateProvider);
    final mostraDisattivati = ref.watch(mostraMediciDisattivatiProvider);
    final fasciaPrincipaleMap = ref.watch(fasciaPrincipaleProvider);
    final distrettoByCodice = ref.watch(distrettoByCodiceProvider);
    final zoneMap = ref.watch(zonaByIdProvider);
    final areaById = ref.watch(areaByIdProvider);

    Iterable<Medico> result = medici;

    // Di base solo gli attivi: qui, in questa scheda, i disattivati si vedono
    // e si modificano solo su richiesta esplicita.
    if (!mostraDisattivati) {
      result = result.where((m) => !m.disattivato);
    }

    // Filtro per ASL: si risolve dal distretto della fascia principale.
    if (aslSelezionate.isNotEmpty) {
      result = result.where((m) {
        final fascia = fasciaPrincipaleMap[m.id];
        if (fascia == null) return false;
        final distretto = distrettoByCodice[fascia.distrettoId];
        return distretto != null &&
            aslSelezionate.contains(distretto.codiceAsl);
      });
    }

    // Filtro per distretti (usa la mappa O(1))
    if (distrettiSelezionati.isNotEmpty) {
      result = result.where((m) {
        final fascia = fasciaPrincipaleMap[m.id];
        return fascia != null && distrettiSelezionati.contains(fascia.distrettoId);
      });
    }

    // Filtro per zone (usa la mappa O(1))
    if (zoneSelezionate.isNotEmpty) {
      result = result.where((m) {
        final fascia = fasciaPrincipaleMap[m.id];
        return fascia != null && zoneSelezionate.contains(fascia.zonaId);
      });
    }

    // Filtro per aree (usa la mappa O(1))
    if (areeSelezionate.isNotEmpty) {
      result = result.where((m) {
        final fascia = fasciaPrincipaleMap[m.id];
        return fascia != null &&
            fascia.idArea != null &&
            areeSelezionate.contains(fascia.idArea);
      });
    }

    // Filtro ricerca testo
    if (_searchQuery.isNotEmpty) {
      result = result.where((m) {
        final fascia = fasciaPrincipaleMap[m.id];
        final zona = fascia != null ? zoneMap[fascia.zonaId] : null;
        final area =
            fascia?.idArea != null ? areaById[fascia!.idArea]?.nome ?? '' : '';
        final haystack = [
          m.nome,
          m.telefono ?? '',
          fascia?.struttura ?? '',
          fascia?.indirizzo ?? '',
          zona?.nome ?? '',
          area,
        ].join(' ').toLowerCase();
        return haystack.contains(_searchQuery);
      });
    }

    return result.toList();
  }

  /// Ordina i medici usando le mappe memoizzate passate dal build().
  List<Medico> _ordinaMedici(
    List<Medico> medici,
    Map<String, Distretto> distrettoPerMedico,
    Map<String, String> zonaPerMedico,
    Map<String, DateTime?> prossimeVisite,
    OrdinamentoMedico ordinamento,
    Map<String, Zona> zoneMap,
  ) {
    final result = List<Medico>.from(medici);

    switch (ordinamento) {
      case OrdinamentoMedico.alfabetico:
        result.sort((a, b) => a.nomeCompleto.compareTo(b.nomeCompleto));
      case OrdinamentoMedico.prossimaVisita:
        result.sort((a, b) {
          final aVisita = prossimeVisite[a.id];
          final bVisita = prossimeVisite[b.id];
          if (aVisita == null && bVisita == null) return 0;
          if (aVisita == null) return 1;
          if (bVisita == null) return -1;
          return aVisita.compareTo(bVisita);
        });
      case OrdinamentoMedico.distretto:
        result.sort((a, b) {
          final aDistretto = distrettoPerMedico[a.id]?.campoDescrittivo ?? '';
          final bDistretto = distrettoPerMedico[b.id]?.campoDescrittivo ?? '';
          return aDistretto.compareTo(bDistretto);
        });
    }

    return result;
  }

  Widget _emptyState(BuildContext context) {
    final aslSelezionate = ref.watch(aslSelezionateProvider);
    final distrettiSelezionati = ref.watch(distrettiSelezionatiProvider);
    final zoneSelezionate = ref.watch(zoneSelezionateProvider);
    final areeSelezionate = ref.watch(areeSelezionateProvider);
    final mostraDisattivati = ref.watch(mostraMediciDisattivatiProvider);

    final bool hasFiltri = aslSelezionate.isNotEmpty ||
        distrettiSelezionati.isNotEmpty ||
        zoneSelezionate.isNotEmpty ||
        areeSelezionate.isNotEmpty ||
        _searchQuery.isNotEmpty;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            hasFiltri ? Icons.search_off_rounded : Icons.medical_services_outlined,
            size: 64,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 16),
          Text(
            hasFiltri ? 'Nessun medico trovato' : 'Nessun medico registrato',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.grey.shade500,
                ),
          ),
          // Ci sono solo medici disattivati, nascosti dall'elenco: dirlo, e
          // offrire il modo di vederli. Senza questo il messaggio sembrerebbe
          // "non esiste nessun medico" con la tabella piena.
          if (!mostraDisattivati && !hasFiltri) ...[
            const SizedBox(height: 4),
            Text(
              'Alcuni medici disattivati sono nascosti.',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => ref
                  .read(mostraMediciDisattivatiProvider.notifier)
                  .state = true,
              icon: const Icon(Icons.visibility_off_outlined),
              label: const Text('Mostra anche i disattivati'),
            ),
          ],
          if (hasFiltri) ...[
            const SizedBox(height: 4),
            Text(
              'Prova a modificare i filtri',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () {
                ref.read(aslSelezionateProvider.notifier).clearAll();
                ref.read(distrettiSelezionatiProvider.notifier).clearAll();
                ref.read(zoneSelezionateProvider.notifier).clearAll();
                ref.read(areeSelezionateProvider.notifier).clearAll();
                _searchController.clear();
                setState(() => _searchQuery = '');
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reset filtri'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMedicoTile(
    BuildContext context,
    Medico medico,
    WidgetRef ref,
  ) {
    // Lookup O(1) nelle mappe memoizzate
    final zoneMap = ref.read(zonaByIdProvider);
    final distrettoMap = ref.read(distrettoByCodiceProvider);
    final specializzazioniMap = ref.read(specializzazioneByIdProvider);
    final specializzazione = specializzazioniMap[medico.specializzazioneId];
    final prossimaVisita = ref.read(prossimaVisitaPerMedicoProvider(medico.id));
    final ultimaVisita = ref.watch(ultimeVisiteProvider)[medico.id];
    final fasciaPrincipale = ref.read(fasciaPrincipaleProvider)[medico.id];
    final zona = fasciaPrincipale != null ? zoneMap[fasciaPrincipale.zonaId] : null;
    final distretto = fasciaPrincipale != null
        ? distrettoMap[fasciaPrincipale.distrettoId]
        : null;

    // Distretto e zona su una riga, con etichette fisse: la specializzazione
    // non si scrive (la dice già l'icona accanto al nome).
    final rigaSecondaria = [
      'Distr. ${distretto?.nome ?? '—'}',
      'Zona ${zona?.nome ?? '—'}',
    ].join('  ·  ');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: medico.disattivato
              ? Colors.grey.shade300
              : Theme.of(context).colorScheme.primaryContainer,
          child: Icon(
            specializzazione?.iconaSpecializzazione ?? Icons.local_hospital,
            // Anche l'icona va in grigio: il nome da solo bastava, ma con
            // l'immagine colorata il tile spento non si riconosceva.
            color: medico.disattivato
                ? Colors.grey.shade600
                : Theme.of(context).colorScheme.onPrimaryContainer,
          ),
        ),
        title: Text(
          medico.nomeCompleto,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            // Un medico spento resta leggibile ma si riconosce a colpo
            // d'occhio nell'elenco.
            color: medico.disattivato ? Colors.grey.shade600 : null,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (medico.disattivato)
              Text(
                'Disattivato',
                style: TextStyle(
                  color: Colors.grey.shade700,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            // Specializzazione, distretto e zona su UNA riga sola: erano tre
            // righe, una per dato, per un'informazione che si legge in un
            // colpo d'occhio. La struttura resta solo se presente (è
            // facoltativa e già non tutta la scheda la usa).
            Text(
              rigaSecondaria,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (fasciaPrincipale?.struttura != null &&
                fasciaPrincipale!.struttura!.isNotEmpty)
              Text(
                'Struttura: ${fasciaPrincipale.struttura}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            // Prossima e ultima visita sempre presenti, con la stessa forma:
            // "Ultima Visita : gg/mm/aaaa   Prossima : gg/mm/aaaa". Una casella
            // vuota significa "nessuna visita" (per la prossima: nessun
            // concordato/confermato futuro), non "dato mancante".
            Text(
              [
                'Ultima Visita : ${ultimaVisita?.formatItalia() ?? '__/__/____'}',
                'Prossima : ${prossimaVisita?.formatItalia() ?? '__/__/____'}',
              ].join('   '),
              style: const TextStyle(fontSize: 12, color: Colors.grey),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        // Niente freccia: il tile è già un tocco per aprire la scheda.
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => MedicoEditScreen(medico: medico),
            ),
          );
        },
      ),
    );
  }
}
