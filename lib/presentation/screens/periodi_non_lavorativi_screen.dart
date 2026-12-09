import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/periodo_non_lavorativo.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/periodi_non_lavorativi_provider.dart';
import 'package:informatoreMS20/presentation/widgets/date_field.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';

/// Elenco dei periodi in cui **non si lavora**, per tutti i medici.
///
/// Lo scheduler li salta: nei giorni coperti non propone appuntamenti, nel
/// Calendario i giorni compaiono marcati "Non lavorativo", e la finestra di
/// dettaglio avverte prima di salvarci sopra un appuntamento.
class PeriodiNonLavorativiScreen extends ConsumerWidget {
  const PeriodiNonLavorativiScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final periodiAsync = ref.watch(periodiNonLavorativiProvider);

    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('Periodi non lavorativi'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Aggiungi periodo',
            onPressed: () => _apriEditor(context, ref),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Ricarica',
            onPressed: () => ref.refresh(periodiNonLavorativiProvider),
          ),
        ],
      ),
      body: periodiAsync.when(
        data: (periodi) {
          if (periodi.isEmpty) {
            return _vuoto(context);
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
            itemCount: periodi.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) return _introduzione(context);
              final periodo = periodi[index - 1];
              return _card(context, ref, periodo);
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Errore: $err'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.refresh(periodiNonLavorativiProvider),
                child: const Text('Riprova'),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _apriEditor(context, ref),
        icon: const Icon(Icons.event_busy_rounded),
        label: const Text('Nuovo periodo'),
      ),
    );
  }

  Widget _introduzione(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'Nei giorni di questi intervalli lo scheduler non propone appuntamenti '
        'per nessun medico. Ferie, festivi e chiusure vanno qui.',
        style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
      ),
    );
  }

  Widget _vuoto(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.beach_access_rounded,
              size: 64,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 12),
            Text(
              'Nessun periodo di stop',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 4),
            Text(
              'Aggiungi ferie, festivi o chiusure: nei giorni indicati non '
              'verranno pianificati appuntamenti.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(
    BuildContext context,
    WidgetRef ref,
    PeriodoNonLavorativo periodo,
  ) {
    final cs = Theme.of(context).colorScheme;
    final descrizione = periodo.descrizione?.trim();
    final oggi = DateTime.now().dateOnly;
    final inCorso = !periodo.dataFine.isBefore(oggi);
    final etichettaGiorni = periodo.giorni == 1
        ? '1 giorno'
        : '${periodo.giorni} giorni';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        isThreeLine: true,
        leading: CircleAvatar(
          backgroundColor: inCorso
              ? Colors.orange.shade100
              : cs.surfaceContainerHighest,
          child: Icon(
            Icons.event_busy_rounded,
            color: inCorso ? Colors.orange.shade800 : cs.onSurfaceVariant,
          ),
        ),
        title: Text(
          descrizione != null && descrizione.isNotEmpty
              ? descrizione
              : _intervallo(periodo),
        ),
        subtitle: Text(
          descrizione != null && descrizione.isNotEmpty
              ? '${_intervallo(periodo)} · $etichettaGiorni'
              : etichettaGiorni,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit, size: 20),
              tooltip: 'Modifica',
              onPressed: () => _apriEditor(context, ref, esistente: periodo),
            ),
            IconButton(
              icon: const Icon(Icons.delete, size: 20, color: Colors.red),
              tooltip: 'Elimina',
              onPressed: () => _elimina(context, ref, periodo),
            ),
          ],
        ),
      ),
    );
  }

  /// "12/08/2026 → 26/08/2026", oppure la sola data per un giorno singolo.
  static String _intervallo(PeriodoNonLavorativo p) {
    if (p.dataInizio.isAtSameMomentAs(p.dataFine)) {
      return p.dataInizio.formatItalia();
    }
    return '${p.dataInizio.formatItalia()} → ${p.dataFine.formatItalia()}';
  }

  Future<void> _apriEditor(
    BuildContext context,
    WidgetRef ref, {
    PeriodoNonLavorativo? esistente,
  }) async {
    final salvato = await showDialog<bool>(
      context: context,
      builder: (_) => _PeriodoEditorDialog(esistente: esistente),
    );
    if (salvato == true) ref.invalidate(calendarioProvider);
  }

  Future<void> _elimina(
    BuildContext context,
    WidgetRef ref,
    PeriodoNonLavorativo periodo,
  ) async {
    final conferma = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Elimina periodo'),
        content: Text(
          'Eliminare ${_intervallo(periodo)}? I giorni tornano disponibili '
          'per la pianificazione.',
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
    if (conferma != true || !context.mounted) return;

    try {
      await ref.read(eliminaPeriodoNonLavorativoProvider)(periodo.id);
      ref.invalidate(calendarioProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Periodo eliminato')));
    } on DataException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}

/// Editor di un periodo: due date (inizio e fine, estremi inclusi) e una
/// descrizione facoltativa.
class _PeriodoEditorDialog extends ConsumerStatefulWidget {
  final PeriodoNonLavorativo? esistente;

  const _PeriodoEditorDialog({this.esistente});

  @override
  ConsumerState<_PeriodoEditorDialog> createState() =>
      _PeriodoEditorDialogState();
}

class _PeriodoEditorDialogState extends ConsumerState<_PeriodoEditorDialog> {
  late DateTime? _inizio;
  late DateTime? _fine;
  late final TextEditingController _descrizione;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    _inizio = widget.esistente?.dataInizio;
    _fine = widget.esistente?.dataFine;
    _descrizione = TextEditingController(
      text: widget.esistente?.descrizione ?? '',
    );
  }

  @override
  void dispose() {
    _descrizione.dispose();
    super.dispose();
  }

  /// Messaggio d'errore dei campi, oppure null se si può salvare.
  String? get _errore {
    if (_inizio == null || _fine == null) return 'Seleziona inizio e fine';
    if (_fine!.isBefore(_inizio!)) {
      return 'La fine non può precedere l\'inizio';
    }
    return null;
  }

  Future<void> _salva() async {
    final errore = _errore;
    if (errore != null || _salvando) return;

    setState(() => _salvando = true);
    final descrizione = _descrizione.text.trim();
    final periodo = PeriodoNonLavorativo(
      // Id nuovo solo per un periodo creato qui: modificare un periodo non
      // deve cambiargli l'identità (è la chiave della riga in tabella).
      id: widget.esistente?.id ?? const Uuid().v4(),
      dataInizio: _inizio!,
      dataFine: _fine!,
      descrizione: descrizione.isEmpty ? null : descrizione,
    );

    try {
      await ref.read(salvaPeriodoNonLavorativoProvider)(periodo);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on DataException catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final modifica = widget.esistente != null;
    return AlertDialog(
      title: Text(modifica ? 'Modifica periodo' : 'Nuovo periodo'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Nei giorni indicati (estremi inclusi) non si lavora: lo '
                'scheduler non propone appuntamenti.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 16),
              DateField(
                label: 'Dal',
                value: _inizio,
                onPick: (picked) => setState(() {
                  _inizio = picked;
                  // Con un solo giorno scelto, la fine lo segue finché
                  // l'utente non la cambia: evita un errore immediato su un
                  // campo ancora vuoto.
                  if (picked != null && _fine == null) _fine = picked;
                }),
              ),
              const SizedBox(height: 12),
              DateField(
                label: 'Al',
                value: _fine,
                onPick: (picked) => setState(() => _fine = picked),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descrizione,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Descrizione (facoltativa)',
                  hintText: 'Es. Ferie di agosto, Santo Patrono',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_errore != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errore!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _salvando ? null : () => Navigator.pop(context, false),
          child: const Text('Annulla'),
        ),
        FilledButton(
          onPressed: _errore != null || _salvando ? null : _salva,
          child: Text(modifica ? 'Salva' : 'Aggiungi'),
        ),
      ],
    );
  }
}
