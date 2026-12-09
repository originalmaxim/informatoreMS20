import 'package:flutter/material.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/presentation/widgets/date_field.dart';

/// Intervallo date in forma **compatta**, per stare sulla stessa riga dei
/// filtri (Storico).
///
/// Mostra una sola caption "Periodo" con il testo `gg/mm → gg/mm`; il tocco
/// apre un dialog con i due campi (`Da` / `A`) e un pulsante "Ultimi 30
/// giorni". Il campo ha lo stesso aspetto di [_CompactFilterField] di
/// `triple_filter_row.dart`, così la riga resta allineata.
///
/// [dataInizio] e [dataFine] sono sempre valorizzate: il chiamante le tiene in
/// stato e le riceve aggiornate da [onChanged]. Il dialog non applica un range
/// incompleto: "Applica" si abilita solo con entrambe le date, così non c'è
/// un salvataggio silenzioso con una data sola.
class CompactDateRangeField extends StatelessWidget {
  const CompactDateRangeField({
    super.key,
    required this.dataInizio,
    required this.dataFine,
    required this.onChanged,
    this.label = 'Periodo',
  });

  final DateTime dataInizio;
  final DateTime dataFine;
  final void Function(DateTime inizio, DateTime fine) onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    // Il campo è sempre "attivo" (un intervallo c'è sempre), ma lo si tiene
    // nello stesso tono dei filtri spenti finché è quello di default: il
    // colore primario resta il segnale di un filtro che l'utente ha cambiato.
    final oggi = DateTime.now().dateOnly;
    final defaultInizio = oggi.subtract(const Duration(days: 29));
    final personalizzato =
        !dataInizio.isSameDay(defaultInizio) || !dataFine.isSameDay(oggi);
    final color = personalizzato ? colorScheme.primary : colorScheme.onSurfaceVariant;

    return InkWell(
      onTap: () => _apriDialog(context),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          border: Border.all(
            color: personalizzato ? colorScheme.primary : colorScheme.outlineVariant,
            width: personalizzato ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            // Testo dell'intervallo: abbastanza piccolo da stare in una
            // cella stretta, con i puntini se non entra.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${dataInizio.formatGiornoMese()} → ${dataFine.formatGiornoMese()}',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                color: colorScheme.surface,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _apriDialog(BuildContext context) async {
    var inizio = dataInizio;
    var fine = dataFine;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            final puoApplicare =
                inizio.isBefore(fine) || inizio.isSameDay(fine);

            return AlertDialog(
              title: const Text('Periodo'),
              content: SizedBox(
                width: 280,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DateField(
                      label: 'Da',
                      value: inizio,
                      onPick: (picked) {
                        if (picked == null) return;
                        setStateDialog(() {
                          inizio = picked;
                          if (inizio.isAfter(fine)) fine = inizio;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    DateField(
                      label: 'A',
                      value: fine,
                      onPick: (picked) {
                        if (picked == null) return;
                        setStateDialog(() {
                          fine = picked;
                          if (fine.isBefore(inizio)) inizio = fine;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () {
                          final oggi = DateTime.now().dateOnly;
                          setStateDialog(() {
                            fine = oggi;
                            inizio = oggi.subtract(const Duration(days: 29));
                          });
                        },
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: const Text('Ultimi 30 giorni'),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Annulla'),
                ),
                FilledButton(
                  onPressed: !puoApplicare
                      ? null
                      : () {
                          onChanged(inizio, fine);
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
}
