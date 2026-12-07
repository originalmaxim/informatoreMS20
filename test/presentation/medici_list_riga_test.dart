import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/screens/medici_list_screen.dart';

/// La riga della lista Medici: una sola riga per specializzazione, distretto
/// e zona; nessuna freccia; prossima e ultima visita affiancate.
///
/// E la regola della "prossima visita": contano anche i **confermati** (prima
/// erano ignorati: un appuntamento confermato non veniva mostrato se mancavano
/// concordati).
void main() {
  final medico = Medico(
    id: 'm1',
    nome: 'Rossi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
  );

  final fascia = FasciaOraria(
    id: 'f1',
    idMedico: 'm1',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 7,
    zonaId: 'z1',
  );

  DateTime giorni(int n) {
    final d = DateTime.now().add(Duration(days: n));
    return DateTime(d.year, d.month, d.day, 9, 0);
  }

  List<Override> base(List<CalendarioAppuntamento> appuntamenti) => [
        mediciProvider.overrideWith((ref) async => [medico]),
        fasceOrarieProvider.overrideWith((ref) async => [fascia]),
        calendarioProvider.overrideWith((ref) async => appuntamenti),
        specializzazioneProvider.overrideWith(
          (ref) async => const [
            Specializzazione(id: 's1', nome: 'Cardiologia', icona: Icons.favorite),
          ],
        ),
        distrettoProvider.overrideWith(
          (ref) async => const [
            Distretto(
              codice: 7,
              nrDistretto: 7,
              nome: 'Milano Centro',
              codiceAsl: 1,
            ),
          ],
        ),
        zoneProvider.overrideWith(
          (ref) async => const [
            Zona(id: 'z1', nome: 'Zona Nord', coloreHex: '#FF0000'),
          ],
        ),
      ];

  test('la prossima visita considera anche i confermati', () async {
    final confermato = CalendarioAppuntamento(
      id: 'c1',
      medicoId: 'm1',
      data: giorni(10),
      stato: StatoCalendario.confermato,
    );
    final c = ProviderContainer(overrides: base([confermato]));
    addTearDown(c.dispose);
    // I provider derivati leggono `valueOrNull`: senza attendere la lettura
    // del calendario vedrebbero ancora lo stato di caricamento (null).
    await c.read(calendarioProvider.future);
    await c.read(mediciProvider.future);

    final prossime = c.read(prossimeVisiteProvider);
    expect(prossime['m1'], isNotNull,
        reason: 'un confermato è un accordo: la prossima visita è la sua data');
    expect(prossime['m1'], confermato.soloData);
  });

  test('la prossima visita è solo un concordato/confermato futuro; '
      'i proposti non contano', () async {
    final proposto = CalendarioAppuntamento(
      id: 'p1',
      medicoId: 'm1',
      data: giorni(2),
      stato: StatoCalendario.proposto,
    );

    // Solo proposto: la casella resta vuota (nessun accordo preso).
    final cProposti = ProviderContainer(overrides: base([proposto]));
    addTearDown(cProposti.dispose);
    await cProposti.read(calendarioProvider.future);
    await cProposti.read(mediciProvider.future);
    expect(cProposti.read(prossimeVisiteProvider)['m1'], isNull,
        reason: 'un proposto non è ancora un appuntamento fissato');

    // Con anche un concordato, vince il concordato.
    final concordato = CalendarioAppuntamento(
      id: 'k1',
      medicoId: 'm1',
      data: giorni(9),
      stato: StatoCalendario.concordato,
    );
    final c = ProviderContainer(overrides: base([proposto, concordato]));
    addTearDown(c.dispose);
    await c.read(calendarioProvider.future);
    await c.read(mediciProvider.future);

    expect(c.read(prossimeVisiteProvider)['m1'], concordato.soloData,
        reason: 'il concordato è un accordo, il proposto solo una ipotesi');
  });

  test('senza concordati/confermati futuri la prossima è null anche se '
      'c\'è un fatto passato', () async {
    final fatto = CalendarioAppuntamento(
      id: 'f1',
      medicoId: 'm1',
      data: giorni(-40),
      stato: StatoCalendario.fatto,
    );
    final c = ProviderContainer(overrides: base([fatto]));
    addTearDown(c.dispose);
    await c.read(calendarioProvider.future);
    await c.read(mediciProvider.future);

    expect(c.read(prossimeVisiteProvider)['m1'], isNull,
        reason: 'non si inventa più una data da ultimo fatto + periodicità');
  });

  test('l\'ultima visita è l\'ultimo appuntamento "fatto" passato', () async {
    final lista = [
      CalendarioAppuntamento(
        id: 'f-vecchio',
        medicoId: 'm1',
        data: giorni(-60),
        stato: StatoCalendario.fatto,
      ),
      CalendarioAppuntamento(
        id: 'f-recente',
        medicoId: 'm1',
        data: giorni(-5),
        stato: StatoCalendario.fatto,
      ),
      // Questo è fatto ma in futuro: un dato incoerente, non è "l'ultima
      // visita effettuata".
      CalendarioAppuntamento(
        id: 'f-futuro',
        medicoId: 'm1',
        data: giorni(5),
        stato: StatoCalendario.fatto,
      ),
      CalendarioAppuntamento(
        id: 'k1',
        medicoId: 'm1',
        data: giorni(-1),
        stato: StatoCalendario.concordato,
      ),
    ];
    final c = ProviderContainer(overrides: base(lista));
    addTearDown(c.dispose);
    await c.read(calendarioProvider.future);
    await c.read(mediciProvider.future);

    expect(c.read(ultimeVisiteProvider)['m1'], giorni(-5).dateOnly);
  });

  testWidgets('riga con Distr./Zona e le due date in forma fissa',
      (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final lista = [
      CalendarioAppuntamento(
        id: 'fatto',
        medicoId: 'm1',
        data: giorni(-30),
        stato: StatoCalendario.fatto,
      ),
      CalendarioAppuntamento(
        id: 'concordato',
        medicoId: 'm1',
        data: giorni(7),
        stato: StatoCalendario.concordato,
      ),
    ];

    await tester.pumpWidget(ProviderScope(
      overrides: base(lista),
      child: const MaterialApp(home: MediciListScreen()),
    ));
    await tester.pumpAndSettle();

    // Distretto e zona con le etichette fisse; la specializzazione non è
    // scritta in chiaro (la dice l'icona).
    final riga = find.textContaining('Distr. Milano Centro').evaluate().single.widget as Text;
    expect(riga.data, contains('Zona Zona Nord'));
    expect(riga.data, isNot(contains('Cardiologia')));

    // Niente freccia.
    expect(find.byIcon(Icons.chevron_right), findsNothing);

    // Le due date nella stessa riga, con la forma fissa e valorizzate.
    final date = find.textContaining('Ultima Visita :').evaluate().single.widget as Text;
    expect(date.data, contains('Prossima :'));
    expect(date.data, isNot(contains('__/__/____')),
        reason: 'qui ci sono sia un fatto sia un concordato futuro');
  });

  testWidgets('senza visite le due caselle restano vuote ma presenti',
      (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: base(const []),
      child: const MaterialApp(home: MediciListScreen()),
    ));
    await tester.pumpAndSettle();

    final date = find.textContaining('Ultima Visita :').evaluate().single.widget as Text;
    expect(
      date.data,
      'Ultima Visita : __/__/____   Prossima : __/__/____',
      reason: 'le etichette restano fisse: la casella vuota vuol dire '
          '"nessuna visita", non "dato mancante"',
    );
  });
}
