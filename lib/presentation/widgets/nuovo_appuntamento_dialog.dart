import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_dettaglio_dialog.dart';

/// Dialog "Nuovo appuntamento", condiviso tra Gestisci e Calendario.
///
/// Chiede solo **medico** e **fascia oraria**: data, ora e annotazioni si
/// compilano nella finestra di dettaglio condivisa, la stessa che si apre
/// toccando un appuntamento in Pianifica. Due schermate, un solo modulo — la
/// finestra si prende lo spazio che serve invece di stare stretto in un
/// popup.
///
/// In Gestisci si apre dal tasto "+". Nel Calendario si apre toccando un
/// giorno e riceve [dataIniziale], che diventa la data proposta nella finestra
/// di dettaglio (e resta modificabile lì).
///
/// Ritorna `true` se l'appuntamento è stato salvato. Lo snackbar dell'esito è
/// mostrato sulla [context] della schermata chiamante: il dialog nel frattempo
/// è già chiuso.
Future<bool> mostraNuovoAppuntamentoDialog(
  BuildContext context,
  WidgetRef ref, {
  DateTime? dataIniziale,
  String titolo = 'Nuovo appuntamento',
}) async {
  Medico? selectedMedico;
  String? selectedFasciaId;

  // 1. Solo medico e fascia. Il "Salva" non scrive nulla: apre la finestra.
  final scelta = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setStateDialog) {
          return AlertDialog(
            title: Text(titolo),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480, maxHeight: 520),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Scegli medico e fascia: data, ora e note si compilano '
                      'nel dettaglio.',
                      style: TextStyle(fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    // `Consumer` e non `ref.read`: i medici possono essere
                    // ancora in caricamento quando il dialog si apre. Leggendo
                    // una volta sola resterebbe la barra di caricamento per
                    // sempre — è successo davvero, e il picker non compariva.
                    Consumer(
                      builder: (ctx, consumerRef, _) {
                        // Solo medici attivi: a un medico disattivato non si
                        // può aggiungere un appuntamento.
                        final mediciAsync =
                            consumerRef.watch(mediciAttiviProvider);
                        return mediciAsync.when(
                          data: (medici) => medici.isEmpty
                              // Tutti i medici sono disattivati: dirlo, invece
                              // di mostrare un picker vuoto che sembra un
                              // guasto.
                              ? const Text(
                                  'Nessun medico attivo. Attiva un medico '
                                  'dalla scheda Medici per aggiungere un '
                                  'appuntamento.',
                                  style: TextStyle(fontSize: 13),
                                )
                              : _MedicoPicker(
                                  selected: selectedMedico,
                                  medici: medici,
                                  onPick: (m) => setStateDialog(() {
                                    selectedMedico = m;
                                    selectedFasciaId = null;
                                  }),
                                  onClear: () => setStateDialog(() {
                                    selectedMedico = null;
                                    selectedFasciaId = null;
                                  }),
                                ),
                          loading: () => const LinearProgressIndicator(),
                          error: (_, _) =>
                              const Text('Errore caricamento medici'),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    if (selectedMedico != null) ...[
                      // `Consumer` e non `ref.watch` fuori dal build: dentro lo
                      // `StatefulBuilder` la sottoscrizione non ricostruisce il
                      // dialog quando le fasce arrivano, e la barra di
                      // caricamento resta lì per sempre.
                      Consumer(
                        builder: (ctx, consumerRef, _) {
                          final fasceAsync = consumerRef.watch(
                            fasceOrarieMedicoProvider(selectedMedico!.id),
                          );
                          return fasceAsync.when(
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
                                // Key legata al medico: cambiando medico il
                                // campo si ricrea, invece di restare con la
                                // fascia del medico precedente.
                                key: ValueKey(selectedMedico!.id),
                                initialValue: selectedFasciaId,
                                isExpanded: true,
                                // Le voci del menu sono su due righe, ma il
                                // campo chiuso ha l'altezza di UNA riga.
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
                                      'Serve per struttura, indirizzo e zona',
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
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) =>
                                    setStateDialog(() => selectedFasciaId = v),
                              );
                            },
                            loading: () => const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: LinearProgressIndicator(),
                            ),
                            error: (_, _) => const SizedBox.shrink(),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annulla'),
              ),
              FilledButton.icon(
                icon: const Icon(Icons.arrow_forward_rounded),
                label: const Text('Avanti'),
                onPressed: () {
                  if (selectedMedico == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Seleziona il medico')),
                    );
                    return;
                  }
                  if (selectedFasciaId == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Seleziona la fascia oraria: serve per struttura, '
                          'indirizzo e zona',
                        ),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
              ),
            ],
          );
        },
      );
    },
  );

  if (scelta != true || selectedMedico == null || selectedFasciaId == null) {
    return false;
  }

  // 2. La fascia scelta: l'id non basta, servono `nr` (0 = principale), che le
  //    altre schermate leggono come numero progressivo, e la fascia stessa per
  //    sostituire i dati nel dettaglio.
  final fasceMedico =
      ref.read(fasceOrarieMedicoProvider(selectedMedico!.id)).valueOrNull ??
      const <FasciaOraria>[];
  final fasciaSelezionata = fasceMedico
      .where((f) => f.id == selectedFasciaId)
      .firstOrNull;
  // `mounted`: il dialog è stato chiuso mentre si leggevano le fasce, quindi
  // il context della schermata può essere smontato.
  if (!context.mounted) return false;
  if (fasciaSelezionata == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Fascia oraria non più disponibile: riprova.'),
      ),
    );
    return false;
  }

  // 3. Finestra di dettaglio: data (quella del giorno toccato, se c'è), ora,
  //    annotazioni. Gli appuntamenti creati qui nascono concordati al primo
  //    salvataggio: "Annulla appuntamento"/"Effettuato" non hanno senso su una
  //    riga che non esiste ancora.
  final giorno = dataIniziale ?? DateTime.now().add(const Duration(days: 1));
  // Copia locale non-null: `selectedMedico` è assegnata dentro la closure del
  // dialog, quindi Dart non può promuoverla a non-null.
  final medico = selectedMedico!;
  final bozza = CalendarioAppuntamento(
    // Id vuoto: viene generato al salvataggio, così una finestra annullata non
    // consuma un uuid e non può lasciare righe orfane.
    id: '',
    medicoId: medico.id,
    data: DateTime(giorno.year, giorno.month, giorno.day, 9, 0),
    stato: StatoCalendario.concordato,
    fasciaNumero: fasciaSelezionata.nr,
    fasciaOrariaId: selectedFasciaId,
  );

  final salvato = await mostraAppuntamentoDettaglio(
    context,
    ref,
    app: bozza,
    medico: medico,
    statoSuConferma: StatoCalendario.concordato,
    mostraAzioniStato: false,
    nuovo: true,
    messaggioConferma: 'Appuntamento aggiunto',
  );
  if (salvato) ref.invalidate(calendarioProvider);
  return salvato;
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
