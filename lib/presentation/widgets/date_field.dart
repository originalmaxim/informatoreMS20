import 'package:flutter/material.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';

/// Campo data con picker, usato dal dialog "Nuovo appuntamento" e dal dialog
/// dell'intervallo date di Gestisci.
///
/// `onPick(null)` significa "campo svuotato" (icona ×): l'azzeramento passa
/// dallo stesso canale della scelta, così non serve una data sentinella.
class DateField extends StatelessWidget {
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onPick;

  const DateField({
    super.key,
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
