import 'package:flutter/material.dart';

/// Intestazione standard delle schermate: `AQUAVIS - <sezione>`.
///
/// Il testo è volutamente più piccolo del `titleLarge` di default (22px): su
/// un telefono da 360px "AQUAVIS - Calendario" con le icone di azione a destra
/// non ci sta e verrebbe troncato o mandato a capo. A 17px entra anche nelle
/// schermate con due-tre azioni in AppBar.
class TitoloPagina extends StatelessWidget {
  const TitoloPagina(this.sezione, {super.key});

  /// Nome della sezione, es. `Pianifica`, `Calendario`, `Specializzazioni`.
  final String sezione;

  @override
  Widget build(BuildContext context) {
    // `FittedBox` invece di un semplice `Text`: i nomi lunghi
    // ("Specializzazioni", "Periodi non lavorativi") con due o tre icone a
    // destra non entrano a 360px, e a 17px verrebbero troncati con i puntini.
    // Così il testo si rimpicciolisce solo quanto basta e resta intero.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.center,
      child: Text(
        'AQUAVIS - $sezione',
        maxLines: 1,
        style: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}
