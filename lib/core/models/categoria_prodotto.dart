import 'package:equatable/equatable.dart';

import 'prodotto.dart';

/// Un gruppo dell'elenco Prodotti: la categoria del catalogo con i suoi
/// articoli.
class CategoriaProdotto extends Equatable {
  final int id;
  final String descrizione;
  final List<Prodotto> prodotti;

  const CategoriaProdotto({
    required this.id,
    required this.descrizione,
    required this.prodotti,
  });

  @override
  List<Object?> get props => [id, descrizione, prodotti];
}
