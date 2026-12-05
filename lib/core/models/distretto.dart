import 'package:equatable/equatable.dart';

class Distretto extends Equatable {
  final int codice;
  final int nrDistretto; // Numero del distretto
  final String nome; // Nome breve (colonna `nome`): si usa dove lo spazio è poco
  final String descrizione; // Descrizione estesa (colonna `descrizione`)
  final int codiceAsl; // Foreign key all'ASL

  const Distretto({
    required this.codice,
    required this.nrDistretto,
    required this.nome,
    this.descrizione = '',
    required this.codiceAsl,
  });

  /// Testo da mostrare nelle liste: il nome breve, con la descrizione come
  /// riserva per le righe in cui il nome è ancora vuoto.
  String get etichetta => nome.trim().isNotEmpty ? nome : descrizione;

  String get campoDescrittivo => '$nrDistretto - $etichetta'; // Campo combinato per ricerche

  Distretto copyWith({
    int? codice,
    int? nrDistretto,
    String? nome,
    String? descrizione,
    int? codiceAsl,
  }) {
    return Distretto(
      codice: codice ?? this.codice,
      nrDistretto: nrDistretto ?? this.nrDistretto,
      nome: nome ?? this.nome,
      descrizione: descrizione ?? this.descrizione,
      codiceAsl: codiceAsl ?? this.codiceAsl,
    );
  }

  /// Entrambe le colonne sono scritte: `descrizione` è NOT NULL nello schema
  /// e resta modificabile. Per un distretto nuovo, se la descrizione è vuota,
  /// la si allinea al nome, così non resta una riga vuota.
  Map<String, dynamic> toJson() {
    return {
      'codice': codice,
      'nrDistretto': nrDistretto,
      'nome': nome,
      'descrizione': descrizione.trim().isNotEmpty ? descrizione : nome,
      'codiceAsl': codiceAsl,
    };
  }

  factory Distretto.fromJson(Map<String, dynamic> json) {
    // Fallback per nrDistretto: usa il codice se non presente
    final nrDistrettoValue = json['nrDistretto'] ?? json['codice'];
    final descrizioneValue = json['descrizione'] as String?;
    // Fallback incrociato: copre le righe in cui una delle due colonne è
    // ancora vuota (schemi importati prima dell'aggiunta di `nome`).
    final nomeValue = (json['nome'] as String?) ?? descrizioneValue ?? '';
    return Distretto(
      codice: json['codice'] is int
          ? json['codice'] as int
          : int.parse(json['codice'].toString()),
      nrDistretto: nrDistrettoValue is int
          ? nrDistrettoValue as int
          : int.parse(nrDistrettoValue.toString()),
      nome: nomeValue,
      descrizione: descrizioneValue ?? nomeValue,
      codiceAsl: json['codiceAsl'] is int
          ? json['codiceAsl'] as int
          : int.parse(json['codiceAsl'].toString()),
    );
  }

  @override
  List<Object?> get props => [codice, nrDistretto, nome, descrizione, codiceAsl];
}