import 'package:equatable/equatable.dart';

/// Area di visitazione: corrisponde alla tabella 'aree' di Supabase.
///
/// L'`id` è la chiave formattata a partire dal codice area
/// (es. codice 7 -> 'A007'); la sentinella -1 (non geolocalizzato) -> '0000'.
/// Il nome sta in due colonne: `nome` (breve, usata dove lo spazio è poco) e
/// `descrizione` (estesa). In tabella le colonne si chiamano fisicamente
/// `Nome` e `Area` (maiuscole, come i vecchi campi Firestore).
class Area extends Equatable {
  final String id; // chiave, es. 'A007' o '0000'
  final String nome; // colonna `Nome`: nome breve
  final String descrizione; // colonna `Area`: descrizione estesa

  const Area({
    required this.id,
    required this.nome,
    this.descrizione = '',
  });

  /// Testo da mostrare nelle liste: il nome breve, con la descrizione come
  /// riserva per le righe in cui il nome è ancora vuoto.
  String get etichetta => nome.trim().isNotEmpty ? nome : descrizione;

  /// Id della sentinella "NON GEOLOCALIZZATO", protetta dalle operazioni CRUD.
  static const String idNonGeolocalizzato = '0000';

  /// Ricompone la chiave documento dall'id numerico dell'area,
  /// in modo coerente con `format_area_id` nello script Python:
  /// -1 -> '0000', altrimenti 'A' + numero a 3 cifre (es. 7 -> 'A007').
  static String formattaCodice(int codice) {
    if (codice == -1) return idNonGeolocalizzato;
    return 'A${codice.toString().padLeft(3, '0')}';
  }

  Area copyWith({
    String? id,
    String? nome,
    String? descrizione,
  }) {
    return Area(
      id: id ?? this.id,
      nome: nome ?? this.nome,
      descrizione: descrizione ?? this.descrizione,
    );
  }

  /// Per un'area nuova, se la descrizione è vuota la si allinea al nome: la
  /// colonna `Area` è NOT NULL e non deve restare una riga vuota.
  Map<String, dynamic> toJson() {
    return {
      'Nome': nome,
      'Area': descrizione.trim().isNotEmpty ? descrizione : nome,
    };
  }

  @override
  List<Object?> get props => [id, nome, descrizione];
}