import 'package:equatable/equatable.dart';

/// Un intervallo di giorni in cui **non si lavora** (ferie, festivi,
/// chiusure), escluso dalla pianificazione dello scheduler per **tutti** i
/// medici.
///
/// Gli estremi sono inclusi: `dataInizio = dataFine` significa un solo giorno.
/// Le date sono giorni interi (orario azzerato), così il confronto con
/// `CalendarioAppuntamento.soloData` non dipende dall'ora.
class PeriodoNonLavorativo extends Equatable {
  final String id;
  final DateTime dataInizio;
  final DateTime dataFine;

  /// Etichetta facoltativa ("Ferie di agosto", "Santo Patrono").
  final String? descrizione;

  const PeriodoNonLavorativo({
    required this.id,
    required this.dataInizio,
    required this.dataFine,
    this.descrizione,
  });

  /// Numero di giorni dell'intervallo, estremi inclusi.
  int get giorni => dataFine.difference(dataInizio).inDays + 1;

  /// true se [giorno] cade nell'intervallo (estremi inclusi).
  bool include(DateTime giorno) {
    final g = DateTime(giorno.year, giorno.month, giorno.day);
    return !g.isBefore(dataInizio) && !g.isAfter(dataFine);
  }

  PeriodoNonLavorativo copyWith({
    String? id,
    DateTime? dataInizio,
    DateTime? dataFine,
    String? descrizione,
  }) {
    return PeriodoNonLavorativo(
      id: id ?? this.id,
      dataInizio: dataInizio ?? this.dataInizio,
      dataFine: dataFine ?? this.dataFine,
      descrizione: descrizione ?? this.descrizione,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      // Solo giorno ('YYYY-MM-DD'): la colonna è `text` e il valore non deve
      // dipendere dall'ora né dal fuso.
      'dataInizio': _dataIso(dataInizio),
      'dataFine': _dataIso(dataFine),
      'descrizione': descrizione,
    };
  }

  factory PeriodoNonLavorativo.fromJson(Map<String, dynamic> json) {
    return PeriodoNonLavorativo(
      id: json['id'] as String,
      dataInizio: _soloGiorno(DateTime.parse(json['dataInizio'] as String)),
      dataFine: _soloGiorno(DateTime.parse(json['dataFine'] as String)),
      descrizione: json['descrizione'] as String?,
    );
  }

  static DateTime _soloGiorno(DateTime d) => DateTime(d.year, d.month, d.day);

  /// 'YYYY-MM-DD' senza orario.
  static String _dataIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  List<Object?> get props => [id, dataInizio, dataFine, descrizione];
}
