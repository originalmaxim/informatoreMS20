import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';

/// Storico di **tutte** le visite di un medico.
///
/// Non ha filtri: mostra dal più recente al più vecchio ogni appuntamento
/// salvato in tabella, comprese le date future. I **proposti** non compaiono:
/// sono generati in memoria dallo scheduler, non esistono in tabella e quindi
/// non fanno parte del calendario salvato.
///
/// In testa c'è l'intestazione del medico (nome, telefono, email, prodotti,
/// annotazioni) con il pulsante che apre l'elenco di tutte le sue fasce.
class StoricoMedicoScreen extends ConsumerWidget {
  final String medicoId;

  const StoricoMedicoScreen({super.key, required this.medicoId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final medico = ref.watch(medicoByIdProvider)[medicoId];
    final calendarioAsync = ref.watch(calendarioProvider);
    final appuntamenti = ref.watch(appuntamentiPerMedicoProvider(medicoId));

    final fasciaById = ref.watch(fasciaByIdProvider);
    final fasciaPrincipale = ref.watch(fasciaPrincipaleProvider);
    final zonaById = ref.watch(zonaByIdProvider);
    final fasceMedico = (ref.watch(fasceOrarieProvider).valueOrNull ??
            const <FasciaOraria>[])
        .where((f) => f.idMedico == medicoId)
        .toList()
      ..sort((a, b) => a.nr.compareTo(b.nr));

    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('Storico visite'),
        centerTitle: true,
      ),
      body: calendarioAsync.when(
        data: (_) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _IntestazioneMedico(
              medicoId: medicoId,
              medico: medico,
              fasce: fasceMedico,
            ),
            const SizedBox(height: 12),
            if (appuntamenti.isEmpty)
              _emptyState(context)
            else
              for (final app in appuntamenti)
                _RigaStorico(
                  app: app,
                  fascia: _fasciaDellAppuntamento(
                    app,
                    fasciaById: fasciaById,
                    fasceMedico: fasceMedico,
                    principale: fasciaPrincipale[medicoId],
                  ),
                  zona: _zonaDellAppuntamento(
                    app,
                    fasciaById: fasciaById,
                    fasceMedico: fasceMedico,
                    principale: fasciaPrincipale[medicoId],
                    zonaById: zonaById,
                  ),
                ),
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Errore: $err')),
      ),
    );
  }

  /// Fascia dell'appuntamento: prima quella collegata (`fasciaOrariaId`), poi
  /// quella con lo stesso numero (`fasciaNumero`, per le righe vecchie) e
  /// infine la principale del medico. Il ripiego serve anche agli
  /// appuntamenti senza fascia, che devono comunque mostrare una sede.
  FasciaOraria? _fasciaDellAppuntamento(
    CalendarioAppuntamento app, {
    required Map<String, FasciaOraria> fasciaById,
    required List<FasciaOraria> fasceMedico,
    FasciaOraria? principale,
  }) {
    final daId = app.fasciaOrariaId != null
        ? fasciaById[app.fasciaOrariaId]
        : null;
    if (daId != null) return daId;
    if (app.fasciaNumero != null) {
      for (final f in fasceMedico) {
        if (f.nr == app.fasciaNumero) return f;
      }
    }
    return principale;
  }

  String? _zonaDellAppuntamento(
    CalendarioAppuntamento app, {
    required Map<String, FasciaOraria> fasciaById,
    required List<FasciaOraria> fasceMedico,
    FasciaOraria? principale,
    required Map<String, Zona> zonaById,
  }) {
    final fascia = _fasciaDellAppuntamento(
      app,
      fasciaById: fasciaById,
      fasceMedico: fasceMedico,
      principale: principale,
    );
    if (fascia == null) return null;
    final zona = zonaById[fascia.zonaId];
    return zona?.nome;
  }

  Widget _emptyState(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(Icons.event_busy_outlined, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          Text(
            'Nessun appuntamento salvato',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }
}

/// Intestazione della pagina: anagrafica del medico e pulsante per le fasce.
class _IntestazioneMedico extends StatelessWidget {
  const _IntestazioneMedico({
    required this.medicoId,
    required this.medico,
    required this.fasce,
  });

  final String medicoId;
  final Medico? medico;
  final List<FasciaOraria> fasce;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              medico?.nomeCompleto ?? 'Medico sconosciuto',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            _rigaInfo(
              context,
              icona: Icons.phone_rounded,
              etichetta: 'Telefono',
              valore: medico?.telefono,
            ),
            _rigaInfo(
              context,
              icona: Icons.alternate_email_rounded,
              etichetta: 'Email',
              valore: medico?.email,
            ),
            _rigaInfo(
              context,
              icona: Icons.inventory_2_outlined,
              etichetta: 'Prodotti',
              valore: medico?.prodotti,
            ),
            _rigaInfo(
              context,
              icona: Icons.notes_rounded,
              etichetta: 'Annotazioni',
              valore: medico?.annotazioni,
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => _FasceMedicoDialog(medicoId: medicoId),
                ),
                icon: Icon(Icons.schedule_rounded, size: 18, color: cs.primary),
                label: Text(
                  fasce.isEmpty
                      ? 'Fasce orarie'
                      : 'Fasce orarie (${fasce.length})',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Una riga dell'anagrafica sempre presente: il campo mancante mostra `—`,
  /// così telefono, email, prodotti e annotazioni non "spariscono" in
  /// silenzio e l'intestazione mantiene lo stesso ordine per ogni medico.
  Widget _rigaInfo(
    BuildContext context, {
    required IconData icona,
    required String etichetta,
    required String? valore,
  }) {
    final testo = valore?.trim();
    final vuoto = testo == null || testo.isEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icona,
            size: 15,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '$etichetta: ${vuoto ? '—' : testo}',
              style: TextStyle(
                fontSize: 13,
                color: vuoto
                    ? Colors.grey.shade500
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Una visita nello storico: data, orario, indirizzo, zona e annotazioni
/// dell'appuntamento (distinte da quelle del medico).
class _RigaStorico extends StatelessWidget {
  const _RigaStorico({
    required this.app,
    required this.fascia,
    required this.zona,
  });

  final CalendarioAppuntamento app;
  final FasciaOraria? fascia;
  final String? zona;

  @override
  Widget build(BuildContext context) {
    final colore = app.stato.colore;

    final indirizzo = fascia?.indirizzo?.trim();
    final zonaCorrente = zona?.trim();
    final rigaIndirizzo = [
      if (indirizzo != null && indirizzo.isNotEmpty) indirizzo,
      if (zonaCorrente != null && zonaCorrente.isNotEmpty) zonaCorrente,
    ].join(' - ');

    final annotazioni = app.annotazioni?.trim();
    final hasAnnotazioni = annotazioni != null && annotazioni.isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colore.withValues(alpha: 0.5), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${app.soloData.formatItalia()}  ·  ${app.oraFormattata}',
                    style: TextStyle(
                      color: colore,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colore.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    app.stato.label,
                    style: TextStyle(
                      color: colore,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                ),
              ],
            ),
            if (rigaIndirizzo.isNotEmpty) ...[
              const SizedBox(height: 5),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.place_rounded,
                    size: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      rigaIndirizzo,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (hasAnnotazioni) ...[
              const SizedBox(height: 5),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.sticky_note_2_outlined,
                    size: 13,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      annotazioni,
                      style: TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Popup con l'elenco di tutte le fasce del medico.
///
/// Legge zone, distretti e aree con `watch`: quando il popup si apre i nomi
/// possono essere ancora in caricamento, e risolverli una volta sola
/// lascerebbe "—" per sempre.
class _FasceMedicoDialog extends ConsumerWidget {
  const _FasceMedicoDialog({required this.medicoId});

  final String medicoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zone = ref.watch(zonaByIdProvider);
    final distretti = ref.watch(distrettoByCodiceProvider);
    final aree = ref.watch(areaByIdProvider);
    // Lette qui dentro e non passate dall'esterno: se al momento del tocco le
    // fasce stavano ancora arrivando, il popup si popola appena arrivano.
    final fasce = (ref.watch(fasceOrarieProvider).valueOrNull ??
            const <FasciaOraria>[])
        .where((f) => f.idMedico == medicoId)
        .toList()
      ..sort((a, b) => a.nr.compareTo(b.nr));

    return AlertDialog(
      title: const Text('Fasce orarie'),
      content: SizedBox(
        width: double.maxFinite,
        child: fasce.isEmpty
            ? const Text('Nessuna fascia oraria')
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < fasce.length; i++) ...[
                      _rigaFascia(
                        context,
                        fascia: fasce[i],
                        zona: zone[fasce[i].zonaId]?.nome,
                        distretto: distretti[fasce[i].distrettoId]
                            ?.campoDescrittivo,
                        area: fasce[i].idArea != null
                            ? aree[fasce[i].idArea]?.etichetta
                            : null,
                      ),
                      if (i < fasce.length - 1) const Divider(height: 16),
                    ],
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Chiudi'),
        ),
      ],
    );
  }

  Widget _rigaFascia(
    BuildContext context, {
    required FasciaOraria fascia,
    required String? zona,
    required String? distretto,
    required String? area,
  }) {
    final giorni = fascia.tuttiIGiorni
        ? 'Tutti i giorni'
        : fascia.giorniSettimana!.map((g) => g.labelBreve).join(', ');

    final indirizzo = fascia.indirizzo?.trim();
    final rigaIndirizzo = [
      if (indirizzo != null && indirizzo.isNotEmpty) indirizzo,
      if (zona != null && zona.isNotEmpty) zona,
    ].join(' • ');

    final dettagli = [
      if (distretto != null && distretto.isNotEmpty) 'Distr. $distretto',
      if (area != null && area.isNotEmpty) 'Area $area',
      if (fascia.struttura != null && fascia.struttura!.trim().isNotEmpty)
        fascia.struttura!.trim(),
      if (fascia.tempoVisitaMinuti != null)
        '${fascia.tempoVisitaMinuti} min',
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (fascia.isFittizia) ...[
              Icon(
                Icons.visibility_off_rounded,
                size: 14,
                color: Colors.grey.shade600,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              '${fascia.inizio.formatTime()} - ${fascia.fine.formatTime()}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                giorni,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (fascia.isFittizia)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Disattivata',
                  style: TextStyle(fontSize: 10, color: Colors.grey.shade700),
                ),
              ),
          ],
        ),
        if (rigaIndirizzo.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            rigaIndirizzo,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
          ),
        ],
        if (dettagli.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            dettagli,
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          ),
        ],
      ],
    );
  }
}
