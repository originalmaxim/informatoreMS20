import 'package:informatoreMS20/core/models/categoria_prodotto.dart';

/// Contratto per la lettura del catalogo prodotti.
///
/// Il catalogo è di sola lettura: l'app lo mostra e raccoglie le selezioni,
/// non modifica gli articoli.
abstract class CatalogoRepository {
  /// Categorie con dentro i loro prodotti, già ordinate per la schermata.
  Future<List<CategoriaProdotto>> getCatalogo();
}
