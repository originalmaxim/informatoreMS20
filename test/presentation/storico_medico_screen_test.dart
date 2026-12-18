import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/screens/storico_medico_screen.dart';

/// Storico del singolo medico: anagrafica in testa, tutte le righe salvate
/// (anche future, senza proposti), data/ora/indirizzo/zona/annotazioni e
/// popup con tutte le fasce.
void main() {
  final medico = const Medico(
    id: 'm1',
    nome: 'Dott. Mario Rossi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
    telefono: '333 1234567',
    email: 'mario.rossi@example.it',
    prodotti: 'Crema X, Gel Y',
    annotazioni: 'Preferisce il mattino',
  );

  final fasciaPrincipale = FasciaOraria(
    id: 'f1',
    idMedico: 'm1',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 7,
    zonaId: 'z1',
    struttura: 'Poliambulatorio Centrale',
    indirizzo: 'Via Marconi 1',
    tempoVisitaMinuti: 20,
    giorniSettimana: const [GiornoSettimana.lunedi, GiornoSettimana.mercoledi],
  );

  final fasciaSecondaria = FasciaOraria(
    id: 'f2',
    idMedico: 'm1',
    nr: 1,
    minutiInizio: 15 * 60,
    minutiFine: 18 * 60,
    distrettoId: 8,
    zonaId: 'z2',
    indirizzo: 'Via Roma 2',
    isFittizia: true,
  );

  final fatto = CalendarioAppuntamento(
    id: 'a1',
    medicoId: 'm1',
    data: DateTime(2026, 11, 3, 9, 30),
    stato: StatoCalendario.fatto,
    fasciaOrariaId: 'f1',
    annotazioni: 'Visita annuale',
  );

  final futuro = CalendarioAppuntamento(
    id: 'a2',
    medicoId: 'm1',
    data: DateTime(2027, 2, 10, 15, 0),
    stato: StatoCalendario.concordato,
    fasciaOrariaId: 'f2',
    annotazioni: 'Portare gli esami',
  );

  final annullato = CalendarioAppuntamento(
    id: 'a3',
    medicoId: 'm1',
    // Senza fasciaOrariaId: la riga deve ripiegare su fasciaNumero.
    data: DateTime(2026, 10, 1, 8, 0),
    stato: StatoCalendario.annullato,
    fasciaNumero: 0,
  );

  final proposto = CalendarioAppuntamento(
    id: 'a4',
    medicoId: 'm1',
    data: DateTime(2027, 3, 1, 10, 0),
    stato: StatoCalendario.proposto,
    fasciaOrariaId: 'f1',
    annotazioni: 'PROPOSTA DA NON MOSTRARE',
  );

  Widget build() {
    return ProviderScope(
      overrides: [
        calendarioProvider.overrideWith(
          (ref) async => [fatto, futuro, annullato, proposto],
        ),
        mediciProvider.overrideWith((ref) async => [medico]),
        fasceOrarieProvider.overrideWith(
          (ref) async => [fasciaPrincipale, fasciaSecondaria],
        ),
        zoneProvider.overrideWith(
          (ref) async => const [
            Zona(id: 'z1', nome: 'Zona Nord', coloreHex: '#0066CC'),
            Zona(id: 'z2', nome: 'Zona Sud', coloreHex: '#CC6600'),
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
            Distretto(
              codice: 8,
              nrDistretto: 8,
              nome: 'Milano Nord',
              codiceAsl: 1,
            ),
          ],
        ),
        areaProvider.overrideWith((ref) async => const []),
      ],
      child: const MaterialApp(home: StoricoMedicoScreen(medicoId: 'm1')),
    );
  }

  Future<void> pompa(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(build());
    await tester.pumpAndSettle();
  }

  testWidgets('l\'intestazione porta nome, telefono, email, prodotti e '
      'annotazioni del medico', (tester) async {
    await pompa(tester);

    expect(find.text('Dott. Mario Rossi'), findsOneWidget);
    expect(find.textContaining('333 1234567'), findsOneWidget);
    expect(find.textContaining('mario.rossi@example.it'), findsOneWidget);
    expect(find.textContaining('Crema X, Gel Y'), findsOneWidget);
    expect(find.textContaining('Preferisce il mattino'), findsOneWidget);
  });

  testWidgets('mostra tutte le righe salvate, future comprese, e nessun '
      'proposto', (tester) async {
    await pompa(tester);

    expect(find.textContaining('03/11/2026'), findsOneWidget);
    expect(find.textContaining('10/02/2027'), findsOneWidget);
    expect(find.textContaining('01/10/2026'), findsOneWidget);

    // Proposto escluso: né la data né le sue annotazioni.
    expect(find.textContaining('01/03/2027'), findsNothing);
    expect(find.text('PROPOSTA DA NON MOSTRARE'), findsNothing);
    expect(find.text('Proposto'), findsNothing);

    // Data e orario, indirizzo e zona, annotazioni dell'appuntamento.
    expect(find.textContaining('09:30'), findsOneWidget);
    expect(find.textContaining('Via Marconi 1 - Zona Nord'), findsNWidgets(2),
        reason: 'il fatto e l\'annullato senza fascia ripiegano sulla principale');
    expect(find.textContaining('Via Roma 2 - Zona Sud'), findsOneWidget);
    expect(find.text('Visita annuale'), findsOneWidget);
    expect(find.text('Portare gli esami'), findsOneWidget);

    // Dal più recente al più vecchio: il futuro sta sopra il fatto.
    final yFuturo = tester.getTopLeft(find.textContaining('10/02/2027')).dy;
    final yFatto = tester.getTopLeft(find.textContaining('03/11/2026')).dy;
    expect(yFuturo, lessThan(yFatto));
  });

  testWidgets('il pulsante apre il popup con tutte le fasce del medico',
      (tester) async {
    await pompa(tester);

    await tester.tap(find.text('Fasce orarie (2)'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Fasce orarie'), findsOneWidget);
    expect(find.text('09:00 - 12:00'), findsOneWidget);
    expect(find.text('15:00 - 18:00'), findsOneWidget);
    expect(find.text('Lun, Mer'), findsOneWidget);
    expect(find.text('Tutti i giorni'), findsOneWidget);
    expect(find.text('Via Marconi 1 • Zona Nord'), findsOneWidget);
    expect(find.textContaining('Distr. 7 - Milano Centro'), findsOneWidget);
    expect(find.text('Disattivata'), findsOneWidget);
  });
}
