import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/widgets/date_field.dart';

/// Dialog "Nuovo appuntamento", condiviso tra Gestisci e Calendario.
///
/// In Gestisci si apre dal tasto "+" e parte vuoto. Nel Calendario si apre
/// toccando un giorno e riceve [dataIniziale], così la data è già compilata sul
/// giorno scelto ma resta modificabile dal campo "Data".
///
/// Ritorna `true` se l'appuntamento è stato salvato. Lo snackbar dell'esito è
/// mostrato qui, sulla [context] della schermata chiamante: il dialog nel
/// frattempo è già chiuso.
Future<bool> mostraNuovoAppuntamentoDialog(
  BuildContext context,
  WidgetRef ref, {
  DateTime? dataIniziale,
  String titolo = 'Nuovo appuntamento',
}) async {
  final mediciAsync = ref.read(mediciProvider);

  String? selectedMedicoId;
  String? selectedFasciaId;
  DateTime? selectedDate = dataIniziale == null
      ? null
      : DateTime(dataIniziale.year, dataIniziale.month, dataIniziale.day);
  TimeOfDay? selectedTime;
  Medico? selectedMedico;

  final salvato = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setStateDialog) {
          return AlertDialog(
            title: Text(titolo),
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
                      error: (_, _) => const Text('Errore caricamento medici'),
                    ),

                    const SizedBox(height: 16),

                    // ── Selezione fascia (obbligatoria)
                    if (selectedMedicoId != null) ...[
                      // `Consumer` e non `ref.watch` fuori dal build: dentro
                      // lo `StatefulBuilder` la sottoscrizione non
                      // ricostruiva il dialog quando le fasce arrivavano,
                      // quindi restava la barra di caricamento finché un
                      // `setStateDialog` (es. la scelta della data) non lo
                      // forzava. Con il `Consumer` il combo compare da solo.
                      Consumer(
                        builder: (ctx, consumerRef, _) {
                          final fasceAsync = consumerRef.watch(
                            fasceOrarieMedicoProvider(selectedMedicoId!),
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
                                // fascia del medico precedente (il FormField
                                // tiene il proprio stato e `initialValue`
                                // vale solo alla creazione).
                                key: ValueKey(selectedMedicoId),
                                initialValue: selectedFasciaId,
                                isExpanded: true,
                                // Le voci del menu sono su due righe, ma il
                                // campo chiuso ha l'altezza di UNA riga:
                                // senza `selectedItemBuilder` la stessa
                                // Column viene usata anche lì e trabocca.
                                // Nel campo si mostra una riga sola, nel
                                // menu entrambe.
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
                                              overflow:
                                                  TextOverflow.ellipsis,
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
                                                        f.struttura!
                                                            .isNotEmpty)
                                                      f.struttura!,
                                                    if (f.indirizzo != null &&
                                                        f.indirizzo!
                                                            .isNotEmpty)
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
                                onChanged: (v) => setStateDialog(
                                  () => selectedFasciaId = v,
                                ),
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
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    // ── Data
                    DateField(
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
                          initialTime: selectedTime ??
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
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx, true);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          result.synced
                              ? 'Appuntamento aggiunto'
                              : 'Appuntamento salvato. In attesa di connessione per sincronizzare.',
                        ),
                      ),
                    );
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

  return salvato == true;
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
