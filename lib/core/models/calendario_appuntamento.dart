import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';

/// Stato dell'appuntamento nel calendario.
enum StatoCalendario {
  proposto, // Generato dallo scheduler ma non confermato
  confermato, // Inserito manualmente dall'utente, confermato
  concordato, // Prefissato/confermato collegato all'anagrafica
  fatto, // Appuntamento effettuato
  annullato, // Appuntamento annullato
}

extension StatoCalendarioX on StatoCalendario {
  String get label => switch (this) {
        StatoCalendario.proposto => 'Proposto',
        StatoCalendario.confermato => 'Confermato',
        StatoCalendario.concordato => 'Concordato',
        StatoCalendario.fatto => 'Fatto',
        StatoCalendario.annullato => 'Annullato',
      };

  bool get isConcluso => this == StatoCalendario.fatto || this == StatoCalendario.annullato;

  Color get colore => switch (this) {
        StatoCalendario.proposto => Colors.blue,
        StatoCalendario.confermato => Colors.indigo,
        StatoCalendario.concordato => Colors.teal,
        StatoCalendario.fatto => Colors.green,
        StatoCalendario.annullato => Colors.red,
      };
}

extension CalendarioAppuntamentoScadutoX on CalendarioAppuntamento {
  /// Un appuntamento è "scaduto" se è concordato o confermato e la data è passata
  /// ma non è ancora stato segnato come fatto o annullato.
  bool get isScaduto {
    final oggi = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    return !stato.isConcluso &&
        (stato == StatoCalendario.concordato || stato == StatoCalendario.confermato) &&
        soloData.isBefore(oggi);
  }

  /// true se la riga esiste davvero nella tabella `calendario_appuntamenti`.
  ///
  /// I proposti sono generati dallo scheduler **in memoria** ad ogni
  /// generazione del calendario e non vengono mai scritti in tabella: per loro
  /// [id] è un uuid effimero, rigenerato la volta dopo. Cancellare un proposto
  /// non tocca quindi nulla sul server e non è nemmeno qualcosa che si possa
  /// "annullare" — la voce ricompare alla prossima generazione (a meno che uno
  /// stesso giorno non venga occupato da un appuntamento salvato). Gli altri
  /// stati sono invece righe vere, salvate dall'app o dallo scheduler.
  bool get esisteSuServer => stato != StatoCalendario.proposto;
}

/// Modello per un appuntamento nel calendario (storico + futuri + proposti).
///
/// Raccoglie tutti gli appuntamenti: storico, futuri, e quelli proposti
/// in base alla periodicità dei medici.
class CalendarioAppuntamento extends Equatable {
  final String id;
  final String medicoId;
  final DateTime data; // Data completa con ora
  final String? note;
  final StatoCalendario stato;
  final DateTime? dataCreazione;
  final int? fasciaNumero; // Numero progressivo della fascia oraria scelta (opzionale, backward compat)
  final String? fasciaOrariaId; // Reference alla fascia oraria specifica (opzionale)

  /// Nota libera su **questo** appuntamento (colonna `annotazioni` in tabella).
  ///
  /// È distinta dal `Medico.annotazioni`, che è l'anagrafica del medico: qui si
  /// scrive quello che serve il giorno della visita, senza toccare la scheda
  /// del medico né gli altri suoi appuntamenti.
  final String? annotazioni;
  const CalendarioAppuntamento({
    required this.id,
    required this.medicoId,
    required this.data,
    this.note,
    this.stato = StatoCalendario.proposto,
    this.dataCreazione,
    this.fasciaNumero,
    this.fasciaOrariaId,
    this.annotazioni,
  });

  // Estrae solo la data senza orario
  DateTime get soloData => DateTime(data.year, data.month, data.day);

  // Estrae solo l'ora (per visualizzazione)
  String get oraFormattata => '${data.hour.toString().padLeft(2, '0')}:${data.minute.toString().padLeft(2, '0')}';

  CalendarioAppuntamento copyWith({
    String? id,
    String? medicoId,
    DateTime? data,
    String? note,
    StatoCalendario? stato,
    DateTime? dataCreazione,
    int? fasciaNumero,
    String? fasciaOrariaId,
    String? annotazioni,
  }) {
    return CalendarioAppuntamento(
      id: id ?? this.id,
      medicoId: medicoId ?? this.medicoId,
      data: data ?? this.data,
      note: note ?? this.note,
      stato: stato ?? this.stato,
      dataCreazione: dataCreazione ?? this.dataCreazione,
      fasciaNumero: fasciaNumero ?? this.fasciaNumero,
      fasciaOrariaId: fasciaOrariaId ?? this.fasciaOrariaId,
      annotazioni: annotazioni ?? this.annotazioni,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'medicoId': medicoId,
      'data': data.toIso8601String(),
      'note': note,
      'stato': stato.name,
      'dataCreazione': dataCreazione?.toIso8601String(),
      'fasciaNumero': fasciaNumero,
      'fasciaOrariaId': fasciaOrariaId,
      'annotazioni': annotazioni,
    };
  }

  factory CalendarioAppuntamento.fromJson(Map<String, dynamic> json) {
    return CalendarioAppuntamento(
      id: json['id'] as String,
      medicoId: json['medicoId'] as String,
      data: DateTime.parse(json['data'] as String),
      note: json['note'] as String?,
      stato: StatoCalendario.values.byName(json['stato'] as String),
      dataCreazione: json['dataCreazione'] != null
          ? DateTime.parse(json['dataCreazione'] as String)
          : null,
      fasciaNumero: (json['fasciaNumero'] as num?)?.toInt(),
      fasciaOrariaId: json['fasciaOrariaId'] as String?,
      annotazioni: json['annotazioni'] as String?,
    );
  }

  @override
  List<Object?> get props => [
        id,
        medicoId,
        data,
        note,
        stato,
        dataCreazione,
        fasciaNumero,
        fasciaOrariaId,
        annotazioni,
      ];
}