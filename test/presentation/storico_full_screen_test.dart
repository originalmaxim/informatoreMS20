import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/filtri_storico_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/screens/storico_full_screen.dart';

/// Regressione: lo Storico è una tabella compatta degli appuntamenti conclusi,
/// con intervallo date (default ultimi 30 giorni), ricerca sul medico, filtri
/// Distretto/Zona/Stato (default fatto+annullato), una riga per appuntamento
/// con intestazione di giorno, e il totale effettuati/annullati in fondo.
void main() {
  final medico = Medico(
    id: 'm1',
    nome: 'Rossi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
  );
  final altroMedico = Medico(
    id: 'm2',
    nome: 'Bianchi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
  );

  final fascia = FasciaOraria(
    id: 'f1',
    idMedico: 'm1',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 12,
    zonaId: 'z1',
    idArea: 'A001',
    indirizzo: 'Via Uno',
  );

  DateTime giorniFa(int giorni, {int ora = 9}) {
    final oggi = DateTime.now();
    return DateTime(oggi.year, oggi.month, oggi.day - giorni, ora, 0);
  }

  CalendarioAppuntamento app(
    String id,
    StatoCalendario stato, {
    String medicoId = 'm1',
    required DateTime data,
    String? fasciaOrariaId = 'f1',
  }) =>
      CalendarioAppuntamento(
        id: id,
        medicoId: medicoId,
        data: data,
        stato: stato,
        fasciaOrariaId: fasciaOrariaId,
      );

  /// Uno storico tipico: due fatti di recente, un annullato, un fatto vecchio
  /// (fuori dai 30 giorni) e un concordato (che non deve comparire).
  final appuntamenti = [
    app('fatto-ieri', StatoCalendario.fatto, data: giorniFa(1)),
    app('fatto-oggi', StatoCalendario.fatto, data: giorniFa(0, ora: 10)),
    app('annullato', StatoCalendario.annullato, data: giorniFa(2)),
    app('vecchio', StatoCalendario.fatto, data: giorniFa(60)),
    app('concordato', StatoCalendario.concordato, data: giorniFa(1)),
  ];

  ProviderContainer container({List<CalendarioAppuntamento>? dati}) {
    return ProviderContainer(overrides: [
      calendarioProvider.overrideWith((ref) async => dati ?? appuntamenti),
      mediciProvider.overrideWith((ref) async => [medico, altroMedico]),
      fasceOrarieProvider.overrideWith((ref) async => [fascia]),
      specializzazioneProvider.overrideWith(
        (ref) async => const [
          Specializzazione(id: 's1', nome: 'Cardio', icona: Icons.favorite),
        ],
      ),
      distrettoProvider.overrideWith(
        (ref) async => const [
          Distretto(codice: 12, nrDistretto: 12, nome: 'Dodici', codiceAsl: 1),
        ],
      ),
      zoneProvider.overrideWith(
        (ref) async => const [
          Zona(id: 'z1', nome: 'Zona Nord', coloreHex: '#FF0000'),
        ],
      ),
      areaProvider.overrideWith(
        (ref) async => const [Area(id: 'A001', nome: 'Area Uno')],
      ),
    ]);
  }

  void schermo(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> apri(WidgetTester tester, ProviderContainer c) async {
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: StoricoFullScreen()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('mostra solo i conclusi nel range di default (30 giorni), '
      'con una riga per appuntamento e il totale', (tester) async {
    schermo(tester);
    final c = container();
    addTearDown(c.dispose);
    await apri(tester, c);

    // Lo stato di default è fatto + annullato.
    expect(
      c.read(statiStoricoProvider),
      {StatoCalendario.fatto, StatoCalendario.annullato},
    );

    // Le tre righe visibili: due fatti e un annullato. Il "vecchio" è fuori
    // dai 30 giorni, il "concordato" non è concluso.
    expect(find.text('Rossi'), findsNWidgets(3));
    expect(find.text('Via Uno'), findsNothing,
        reason: 'la riga mostra solo orario, medico e zona');
    expect(find.text('Zona Nord'), findsNWidgets(3));

    // Intestazioni di giorno: "Oggi" e "Ieri" ci sono.
    expect(find.text('Oggi'), findsOneWidget);
    expect(find.text('Ieri'), findsOneWidget);

    // Totale in fondo: due effettuati, un annullato.
    expect(find.text('Effettuati'), findsOneWidget);
    expect(find.text('Annullati'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('totale-effettuati')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('totale-annullati')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('spegnere "Annullati" toglie gli annullati e aggiorna il totale',
      (tester) async {
    schermo(tester);
    final c = container();
    addTearDown(c.dispose);
    await apri(tester, c);

    // Apre il dialog del filtro Stato e toglie la spunta ad Annullato.
    await tester.tap(find.text('Stato'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Annullato'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Applica'));
    await tester.pumpAndSettle();

    expect(find.text('Annullati'), findsOneWidget); // l'etichetta del totale
    expect(
      find.descendant(
        of: find.byKey(const Key('totale-annullati')),
        matching: find.text('0'),
      ),
      findsOneWidget,
      reason: 'nessun annullato in totale',
    );
  });

  testWidgets('la ricerca filtra per nome del medico', (tester) async {
    schermo(tester);
    // Un annullato di un altro medico, nello stesso range.
    final dati = [
      ...appuntamenti,
      app('fatto-bianchi', StatoCalendario.fatto,
          medicoId: 'm2', data: giorniFa(3), fasciaOrariaId: null),
    ];
    final c = container(dati: dati);
    addTearDown(c.dispose);
    await apri(tester, c);

    expect(find.text('Bianchi'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'bianchi');
    await tester.pumpAndSettle();

    expect(find.text('Bianchi'), findsOneWidget);
    expect(find.text('Rossi'), findsNothing);
  });

  testWidgets('toccando una riga si apre il dettaglio in sola lettura',
      (tester) async {
    schermo(tester);
    final c = container();
    addTearDown(c.dispose);
    await apri(tester, c);

    await tester.tap(find.text('Rossi').first);
    await tester.pumpAndSettle();

    // Nessuna azione di scrittura, solo "Chiudi".
    expect(find.text('Conferma'), findsNothing);
    expect(find.text('Annulla appuntamento'), findsNothing);
    expect(find.text('Effettuato'), findsNothing);
    expect(find.text('Chiudi'), findsOneWidget);
  });
}
