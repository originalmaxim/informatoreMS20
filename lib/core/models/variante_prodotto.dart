import 'package:equatable/equatable.dart';

/// Una possibile variante di un prodotto: il valore di un attributo
/// (`Formato` -> `200 ml`, `Formula` -> `Hidro-Control Plus - ...`).
///
/// Le righe della tabella `varianti` contengono una coppia per volta; in
/// `Prodotto` arrivano già raggruppate dal repository.
class VarianteProdotto extends Equatable {
  /// Nome dell'attributo ("Formato", "Formula", "Best Seller").
  final String attributo;

  /// Valore scelto per quell'attributo.
  final String valore;

  const VarianteProdotto({required this.attributo, required this.valore});

  factory VarianteProdotto.fromJson(Map<String, dynamic> json) {
    return VarianteProdotto(
      attributo: (json['attrib'] as String?) ?? '',
      valore: (json['valore'] as String?) ?? '',
    );
  }

  @override
  List<Object?> get props => [attributo, valore];
}
