import 'package:flutter/material.dart';

import 'package:informatoreMS20/core/models/prodotto.dart';

/// `18.9` -> `18,90 €`; null -> `—`.
String formattaEuro(double? valore) {
  if (valore == null) return '—';
  return '${valore.toStringAsFixed(2).replaceAll('.', ',')} €';
}

/// Prezzo del prodotto con il listino barrato accanto quando è diverso.
///
/// Usato sia nella riga dell'elenco sia nella finestra di dettaglio: la
/// regola "listino barrato solo se il prezzo è diverso" sta in un posto solo.
class PrezzoProdotto extends StatelessWidget {
  const PrezzoProdotto({super.key, required this.prodotto, this.grande = false});

  final Prodotto prodotto;

  /// Nella finestra di dettaglio il prezzo è più grande.
  final bool grande;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final prezzo = prodotto.prezzoAttuale;

    // `Wrap` e non `Row`: con caratteri larghi o testo ingrandito il listino
    // barrato va a capo invece di traboccare dalla card a 360px.
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          formattaEuro(prezzo),
          style: TextStyle(
            fontSize: grande ? 20 : 15,
            fontWeight: FontWeight.w700,
            color: prezzo == null ? cs.onSurfaceVariant : cs.primary,
          ),
        ),
        if (prodotto.haSconto)
          Text(
            formattaEuro(prodotto.listini),
            style: TextStyle(
              fontSize: grande ? 14 : 12,
              color: cs.onSurfaceVariant,
              decoration: TextDecoration.lineThrough,
              decorationColor: cs.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}
