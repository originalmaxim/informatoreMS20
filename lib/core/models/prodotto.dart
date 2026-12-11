import 'package:equatable/equatable.dart';

import 'variante_prodotto.dart';

/// Un articolo del catalogo (`prodotti`).
///
/// `listini` è il prezzo di listino, `prezzo` quello praticato: quando
/// differiscono la schermata mostra il listino barrato accanto al prezzo.
/// Le `varianti` non sono una colonna della riga: il repository le unisce
/// dalla tabella `varianti` per SKU.
class Prodotto extends Equatable {
  final int id;

  /// Codice articolo: è la chiave a cui puntano le varianti.
  final String sku;
  final String nome;
  final String? descrizione;
  final int? idcateg;
  final bool offerta;
  final double? listini;
  final double? prezzo;
  final bool disponibile;
  final String? url;

  /// Link dell'immagine principale (la prima del catalogo).
  final String? urlfoto;

  /// Percorso locale dell'immagine (`foto/SKU/01_x.jpg`), non un URL.
  final String? pathFoto;

  final List<VarianteProdotto> varianti;

  const Prodotto({
    required this.id,
    required this.sku,
    required this.nome,
    this.descrizione,
    this.idcateg,
    this.offerta = false,
    this.listini,
    this.prezzo,
    this.disponibile = false,
    this.url,
    this.urlfoto,
    this.pathFoto,
    this.varianti = const <VarianteProdotto>[],
  });

  /// Il prezzo da mostrare: quello praticato, con il listino come riserva.
  double? get prezzoAttuale => prezzo ?? listini;

  /// true quando il prezzo praticato è diverso dal listino: il listino va
  /// mostrato barrato accanto. Il confronto tollera i centesimi (i valori
  /// arrivano da `numeric(8,2)`).
  bool get haSconto {
    final p = prezzo;
    final l = listini;
    return p != null && l != null && (p - l).abs() >= 0.005;
  }

  /// Attributi raggruppati (`Formato` -> [`200 ml`, `500 ml`]), nell'ordine
  /// in cui compaiono nella tabella.
  Map<String, List<String>> get variantiPerAttributo {
    final mappa = <String, List<String>>{};
    for (final v in varianti) {
      if (v.attributo.isEmpty || v.valore.isEmpty) continue;
      mappa.putIfAbsent(v.attributo, () => <String>[]).add(v.valore);
    }
    return mappa;
  }

  Prodotto copyWith({List<VarianteProdotto>? varianti}) {
    return Prodotto(
      id: id,
      sku: sku,
      nome: nome,
      descrizione: descrizione,
      idcateg: idcateg,
      offerta: offerta,
      listini: listini,
      prezzo: prezzo,
      disponibile: disponibile,
      url: url,
      urlfoto: urlfoto,
      pathFoto: pathFoto,
      varianti: varianti ?? this.varianti,
    );
  }

  factory Prodotto.fromJson(Map<String, dynamic> json) {
    return Prodotto(
      id: _intero(json['id']),
      sku: (json['sku'] as String?) ?? '',
      nome: (json['nome'] as String?) ?? '',
      descrizione: json['descrizione'] as String?,
      idcateg: json['idcateg'] == null ? null : _intero(json['idcateg']),
      offerta: json['offerta'] as bool? ?? false,
      listini: _decimale(json['listini']),
      prezzo: _decimale(json['prezzo']),
      disponibile: json['disponibile'] as bool? ?? false,
      url: json['url'] as String?,
      urlfoto: json['urlfoto'] as String?,
      pathFoto: json['pathFoto'] as String?,
    );
  }

  /// PostgREST restituisce `bigint` come numero, ma la cache e i test possono
  /// portarlo come stringa: si accettano entrambi.
  static int _intero(Object? valore) {
    if (valore is int) return valore;
    if (valore is num) return valore.toInt();
    return int.tryParse(valore?.toString() ?? '') ?? 0;
  }

  /// `numeric(8,2)` può arrivare come numero o come stringa ("18.90").
  static double? _decimale(Object? valore) {
    if (valore == null) return null;
    if (valore is num) return valore.toDouble();
    return double.tryParse(valore.toString().replaceAll(',', '.'));
  }

  @override
  List<Object?> get props => [
        id,
        sku,
        nome,
        descrizione,
        idcateg,
        offerta,
        listini,
        prezzo,
        disponibile,
        url,
        urlfoto,
        pathFoto,
        varianti,
      ];
}
