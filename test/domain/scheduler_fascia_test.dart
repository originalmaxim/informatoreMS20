import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/domain/scheduler/calendar_scheduler.dart';

/// Regressione: la fascia usata dallo scheduler va presa dallo slot trovato,
/// non cercata per numero.
///
/// Caso reale: medico con fasce nr 0 e nr 1, dove la nr=0 vale solo in alcuni
/// giorni. Poiché `_trovaSlotLibero` filtra le fasce per giorno, l'indice
/// nella lista filtrata non coincide con `nr`: la vecchia ricerca produceva
/// "nessuna fascia con nr=2" e bloccava l'intero calendario.
void main() {
  final medico = Medico(
    id: 'm1',
    nome: 'Rossi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
  );

  final principale = FasciaOraria(
    id: 'f-nr0',
    idMedico: 'm1',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 1,
    zonaId: 'z1',
    // Solo il lunedì: negli altri giorni la lista filtrata esclude la nr=0.
    giorniSettimana: const [GiornoSettimana.lunedi],
  );

  final secondaria = FasciaOraria(
    id: 'f-nr1',
    idMedico: 'm1',
    nr: 1,
    minutiInizio: 15 * 60,
    minutiFine: 18 * 60,
    distrettoId: 1,
    zonaId: 'z1',
    // Tutti i giorni.
    giorniSettimana: null,
  );

  test('non lancia e genera appuntamenti quando le fasce per giorno slittano',
      () {
    final generati = CalendarScheduler().genera(
      medici: [medico],
      rangeStart: DateTime(2026, 3, 2), // lunedì
      rangeEnd: DateTime(2026, 3, 31),
      esistenti: const [],
      maxMediciPerGiorno: 8,
      fasceOrarie: [principale, secondaria],
    );

    expect(generati, isNotEmpty);
    // Ogni appuntamento punta a una fascia realmente esistente.
    for (final app in generati) {
      expect(
        ['f-nr0', 'f-nr1'],
        contains(app.fasciaOrariaId),
        reason: 'appuntamento con fascia inesistente: ${app.fasciaOrariaId}',
      );
      // `fasciaNumero` è sempre `nr` della fascia (0 = principale),
      // indipendente dal giorno.
      final atteso = app.fasciaOrariaId == 'f-nr0' ? 0 : 1;
      expect(app.fasciaNumero, atteso);
    }
  });

  test('l\'ordinale non cambia con il giorno (martedì vede solo la nr=1)', () {
    // Martedì: `fasceValide` contiene solo la secondaria, che è in posizione 0
    // nella lista filtrata ma resta "Fascia 2" del medico.
    final generati = CalendarScheduler().genera(
      medici: [medico],
      rangeStart: DateTime(2026, 3, 3), // martedì
      rangeEnd: DateTime(2026, 3, 4),
      esistenti: const [],
      maxMediciPerGiorno: 8,
      fasceOrarie: [principale, secondaria],
    );

    expect(generati, isNotEmpty);
    for (final app in generati) {
      expect(app.fasciaOrariaId, 'f-nr1');
      expect(app.fasciaNumero, 1);
    }
  });

  test('2 fasce sempre valide: se lo slot della nr=0 è occupato usa la nr=1',
      () {
    // È il caso reale che produceva "nessuna fascia con nr=2": la prima fascia
    // non ha slot liberi in quel giorno (occupato da un altro medico), quindi
    // `_trovaSlotLibero` passa alla seconda, indice 1 nella lista filtrata.
    final sempreValida0 = FasciaOraria(
      id: 'f-nr0',
      idMedico: 'm1',
      nr: 0,
      minutiInizio: 9 * 60,
      minutiFine: 9 * 60 + 30, // un solo slot da 30 min
      distrettoId: 1,
      zonaId: 'z1',
    );
    final sempreValida1 = FasciaOraria(
      id: 'f-nr1',
      idMedico: 'm1',
      nr: 1,
      minutiInizio: 15 * 60,
      minutiFine: 18 * 60,
      distrettoId: 1,
      zonaId: 'z1',
    );

    // Un secondo medico con la stessa finestra 9-10 occupa lo slot prima di m1.
    final occupante = Medico(
      id: 'a-occupante', // nome alfabeticamente prima: viene processato prima
      nome: 'AAA',
      specializzazioneId: 's1',
      periodicitaGiorni: 30,
    );
    final fasciaOccupante = FasciaOraria(
      id: 'f-occ',
      idMedico: 'a-occupante',
      nr: 0,
      minutiInizio: 9 * 60,
      minutiFine: 10 * 60, // copre lo slot delle 9:00 di m1 (fino alle 10:00)
      distrettoId: 1,
      zonaId: 'z1',
    );

    final generati = CalendarScheduler().genera(
      medici: [medico, occupante],
      rangeStart: DateTime(2026, 3, 2),
      rangeEnd: DateTime(2026, 3, 2),
      esistenti: const [],
      maxMediciPerGiorno: 8,
      fasceOrarie: [sempreValida0, sempreValida1, fasciaOccupante],
    );

    final diM1 = generati.where((a) => a.medicoId == 'm1').toList();
    expect(diM1, isNotEmpty);
    // m1 non può stare alle 9: usa la nr=1, e fasciaNumero vale 1.
    for (final app in diM1) {
      expect(app.fasciaOrariaId, 'f-nr1');
      expect(app.fasciaNumero, 1);
    }
  });
}