import 'package:equatable/equatable.dart';

class Medico extends Equatable {
  final String id;
  final String nome;
  final String specializzazioneId;
  final int periodicitaGiorni;
  final String? calendarioAppuntamentoId; // Foreign key all'evento nel calendario
  final String? annotazioni; // Note libere per il medico
  final String? telefono; // Recapiti telefonici liberi (più numeri con annotazioni)
  final String? email; // Email del medico (visibile solo nella scheda di modifica)
  final String? prodotti; // Prodotti/terapie associate

  /// true = medico spento: non si propone in Pianifica e non si può
  /// selezionare per un nuovo appuntamento. Gli appuntamenti già esistenti
  /// restano visibili (non si cancella la storia).
  ///
  /// È distinto dalle fasce disattivate (`FasciaOraria.isFittizia`): un medico
  /// attivo con tutte le fasce disattive non viene proposto in Pianifica, ma
  /// resta selezionabile per un appuntamento manuale su quelle fasce.
  final bool disattivato;

  const Medico({
    required this.id,
    required this.nome,
    required this.specializzazioneId,
    required this.periodicitaGiorni,
    this.calendarioAppuntamentoId,
    this.annotazioni,
    this.telefono,
    this.email,
    this.prodotti,
    this.disattivato = false,
  });

  String get nomeCompleto => nome;

  /// Sentinella di `copyWith(email:)`: `null` deve poter **svuotare** il campo
  /// (il "Salva" della scheda medico manda null quando si cancella l'email).
  /// Con il normale `?? this.email` un null verrebbe invece letto come "non
  /// passato" e la vecchia email resterebbe in silenzio.
  static const Object _emailNonImpostata = Object();

  Medico copyWith({
    String? id,
    String? nome,
    String? specializzazioneId,
    int? periodicitaGiorni,
    String? calendarioAppuntamentoId,
    String? annotazioni,
    String? telefono,
    Object? email = _emailNonImpostata,
    String? prodotti,
    bool? disattivato,
  }) {
    return Medico(
      id: id ?? this.id,
      nome: nome ?? this.nome,
      specializzazioneId: specializzazioneId ?? this.specializzazioneId,
      periodicitaGiorni: periodicitaGiorni ?? this.periodicitaGiorni,
      calendarioAppuntamentoId: calendarioAppuntamentoId ?? this.calendarioAppuntamentoId,
      annotazioni: annotazioni ?? this.annotazioni,
      telefono: telefono ?? this.telefono,
      email: identical(email, _emailNonImpostata)
          ? this.email
          : email as String?,
      prodotti: prodotti ?? this.prodotti,
      disattivato: disattivato ?? this.disattivato,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'nome': nome,
      'specializzazioneId': specializzazioneId,
      'periodicitaGiorni': periodicitaGiorni,
      'calendarioAppuntamentoId': calendarioAppuntamentoId,
      'annotazioni': annotazioni,
      'telefono': telefono,
      'email': email,
      'prodotti': prodotti,
      'disattivato': disattivato,
    };
  }

  factory Medico.fromJson(Map<String, dynamic> json) {
    return Medico(
      id: json['id'] as String? ?? '',
      nome: json['nome'] as String? ?? '',
      specializzazioneId: json['specializzazioneId'] as String? ?? json['specializzazione'] as String? ?? '',
      periodicitaGiorni: (json['periodicitaGiorni'] as num?)?.toInt() ?? 30,
      calendarioAppuntamentoId: json['calendarioAppuntamentoId'] as String?,
      annotazioni: json['annotazioni'] as String?,
      telefono: json['telefono'] as String?,
      email: json['email'] as String?,
      prodotti: json['prodotti'] as String?,
      disattivato: json['disattivato'] as bool? ?? false,
    );
  }

  @override
  List<Object?> get props => [
        id,
        nome,
        specializzazioneId,
        periodicitaGiorni,
        calendarioAppuntamentoId,
        annotazioni,
        telefono,
        email,
        prodotti,
        disattivato,
      ];
}