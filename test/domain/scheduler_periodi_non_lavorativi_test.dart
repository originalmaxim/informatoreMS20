import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/periodo_non_lavorativo.dart';
import 'package:informatoreMS20/domain/scheduler/calendar_scheduler.dart';
import 'package:informatoreMS20/presentation/providers/periodi_non_lavorativi_provider.dart';

/// Regressione: nei periodi non lavorativi (ferie/festivi/chiusure) lo
/// scheduler non deve proporre appuntamenti per NESSUN medico, e non deve
/// nemmeno spostare la scadenza di un mese: quel giorno è "perso", si riprova
/// il giorno dopo.
void main() {
  final medico = Medico(
    id: 'm1',
    nome: 'Rossi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
  );

  // Tutti i giorni, 9:00-12:00.
  final fascia = FasciaOraria(
    id: 'f1',
    idMedico: 'm1',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 1,
    zonaId: 'z1',
  );

  test('nessun appuntamento nei giorni di stop', () {
    // Ferie: 5-10 marzo 2026 (sei giorni).
    final giorniStop = <DateTime>{
      for (var d = 5; d <= 10; d++) DateTime(2026, 3, d),
    };

    final generati = CalendarScheduler().genera(
      medici: [medico],
      rangeStart: DateTime(2026, 3, 1),
      rangeEnd: DateTime(2026, 3, 31),
      esistenti: const [],
      fasceOrarie: [fascia],
      giorniNonLavorativi: giorniStop,
    );

    expect(generati, isNotEmpty);
    for (final app in generati) {
      expect(
        giorniStop.any((g) =>
            g.year == app.data.year &&
            g.month == app.data.month &&
            g.day == app.data.day),
        isFalse,
        reason: 'appuntamento generato in un giorno di stop: ${app.data}',
      );
    }
  });

  test('un giorno di stop non fa saltare la periodicità di un mese', () {
    // Canditata = 5 marzo, in ferie. Il giorno dopo si riprova: 6 marzo.
    // Con il vecchio comportamento (periodicità applicata anche qui) il medico
    // sarebbe stato sbalzato al 4 aprile.
    final generati = CalendarScheduler().genera(
      medici: [medico],
      rangeStart: DateTime(2026, 3, 5),
      rangeEnd: DateTime(2026, 3, 20),
      esistenti: const [],
      fasceOrarie: [fascia],
      giorniNonLavorativi: {DateTime(2026, 3, 5)},
    );

    expect(generati, hasLength(1));
    expect(generati.single.data.dateOnly, DateTime(2026, 3, 6));
  });

  test('senza periodi il calendario è quello di prima', () {
    final generati = CalendarScheduler().genera(
      medici: [medico],
      rangeStart: DateTime(2026, 3, 1),
      rangeEnd: DateTime(2026, 3, 3),
      esistenti: const [],
      fasceOrarie: [fascia],
    );
    expect(generati, isNotEmpty);
  });

  test('l\'insieme dei giorni comprende tutti i giorni dell\'intervallo', () {
    final periodo = PeriodoNonLavorativo(
      id: 'p1',
      // Sabato 2026-03-07, giorno singolo.
      dataInizio: DateTime(2026, 3, 7),
      dataFine: DateTime(2026, 3, 7),
      descrizione: 'Santo Patrono',
    );
    final giorni = calcolaGiorniNonLavorativi([periodo]);
    expect(giorni, hasLength(1));
    expect(giorni, contains(DateTime(2026, 3, 7)));

    final ferie = PeriodoNonLavorativo(
      id: 'p2',
      dataInizio: DateTime(2026, 8, 1),
      dataFine: DateTime(2026, 8, 31),
    );
    expect(ferie.giorni, 31);
    expect(calcolaGiorniNonLavorativi([ferie]), hasLength(31));
  });

  test('include() rispetta gli estremi e ignora l\'ora', () {
    final p = PeriodoNonLavorativo(
      id: 'p',
      dataInizio: DateTime(2026, 12, 24),
      dataFine: DateTime(2026, 12, 26),
    );
    expect(p.include(DateTime(2026, 12, 24, 18, 30)), isTrue);
    expect(p.include(DateTime(2026, 12, 26, 23, 59)), isTrue);
    expect(p.include(DateTime(2026, 12, 23, 12)), isFalse);
    expect(p.include(DateTime(2026, 12, 27)), isFalse);
  });

  test('il JSON salva solo il giorno, non la data e ora', () {
    final p = PeriodoNonLavorativo(
      id: 'p',
      dataInizio: DateTime(2026, 8, 1, 15, 42),
      dataFine: DateTime(2026, 8, 15, 9, 0),
    );
    final json = p.toJson();
    expect(json['dataInizio'], '2026-08-01');
    expect(json['dataFine'], '2026-08-15');

    final riletto = PeriodoNonLavorativo.fromJson(json);
    expect(riletto.dataInizio, DateTime(2026, 8, 1));
    expect(riletto.dataFine, DateTime(2026, 8, 15));
    expect(riletto, p.copyWith(dataInizio: DateTime(2026, 8, 1),
        dataFine: DateTime(2026, 8, 15)));
  });
}
