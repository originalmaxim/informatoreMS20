import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  /// I test Flutter usano di default il font Ahem, in cui **ogni carattere è
  /// largo un em**: le misure sarebbero circa il doppio di quelle reali. Per un
  /// controllo di layout a 414px serve Roboto, quindi lo si carica dai font
  /// del SDK quando `FLUTTER_ROOT` è disponibile (lo imposta `flutter test`).
  /// Restituisce false se i font non si trovano.
  Future<bool> caricaRoboto() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root == null) return false;
    final dir = Directory('$root/bin/cache/artifacts/material_fonts');
    final loader = FontLoader('Roboto');
    var caricato = false;
    for (final nome in const [
      'roboto-regular.ttf',
      'roboto-medium.ttf',
      'roboto-bold.ttf',
    ]) {
      final file = File('${dir.path}/$nome');
      if (file.existsSync()) {
        loader.addFont(
          Future.value(ByteData.sublistView(file.readAsBytesSync())),
        );
        caricato = true;
      }
    }
    if (!caricato) return false;
    await loader.load();
    return true;
  }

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
    // Il terzo contatore (concordati/confermati) c'è sempre, a zero.
    expect(find.byKey(const Key('totale-concordati')), findsOneWidget);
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

  testWidgets(
      'concordati/confermati non sono accesi di default: accendendoli '
      'compaiono nella tabella e nel terzo totale', (tester) async {
    schermo(tester);
    // Base senza il concordato preesistente: qui contano solo le due righe
    // in corso aggiunte sotto.
    final dati = [
      app('fatto-ieri', StatoCalendario.fatto, data: giorniFa(1)),
      app('fatto-oggi', StatoCalendario.fatto, data: giorniFa(0, ora: 10)),
      app('annullato', StatoCalendario.annullato, data: giorniFa(2)),
      app('concordato-recente', StatoCalendario.concordato,
          data: giorniFa(1)),
      app('confermato-recente', StatoCalendario.confermato,
          data: giorniFa(0, ora: 11)),
    ];
    final c = container(dati: dati);
    addTearDown(c.dispose);
    await apri(tester, c);

    // Di default gli stati accesi sono solo fatto e annullato.
    expect(
      c.read(statiStoricoProvider),
      {StatoCalendario.fatto, StatoCalendario.annullato},
    );
    // Il concordato c'è in tabella il giorno prima, ma non si vede: le righe
    // sono solo i tre conclusi (2 fatti + 1 annullato).
    expect(find.text('Rossi'), findsNWidgets(3));

    // Accende Concordato e Confermato dal filtro Stato.
    await tester.tap(find.text('Stato'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Concordato'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Confermato'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Applica'));
    await tester.pumpAndSettle();

    // Ora le righe sono cinque e il terzo totale conta due.
    expect(find.text('Rossi'), findsNWidgets(5));
    expect(
      find.descendant(
        of: find.byKey(const Key('totale-concordati')),
        matching: find.text('2'),
      ),
      findsOneWidget,
      reason: 'concordati e confermati contano in un unico totale',
    );
  });

  testWidgets(
      'ordinamento: default per data appuntamento (decrescente); '
      '"Data ultima modifica" riordina per ultimo timestamp (updatedAt), '
      'sempre decrescente', (tester) async {
    schermo(tester);
    final oggi = DateTime.now();
    DateTime giornoFa(int giorni, int ora, [int minuto = 0]) => DateTime(
        oggi.year, oggi.month, oggi.day - giorni, ora, minuto);

    // I tre criteri sono in disaccordo di proposito:
    // - data appuntamento → in cima la visita di ieri (10:00);
    // - dataCreazione → in cima di nuovo la visita di ieri (10:00);
    // - updatedAt → in cima la visita più vecchia (09:00), toccata oggi.
    // Se lo Storico usasse `dataCreazione` (o la data della visita) invece
    // della colonna `updatedAt`, l'ordinamento non cambierebbe.
    final dati = [
      CalendarioAppuntamento(
        id: 'visita-vecchia',
        medicoId: 'm1',
        data: giornoFa(3, 9),
        stato: StatoCalendario.fatto,
        fasciaOrariaId: 'f1',
        dataCreazione: giornoFa(2, 8),
        updatedAt: giornoFa(0, 9),
      ),
      CalendarioAppuntamento(
        id: 'visita-recente',
        medicoId: 'm1',
        data: giornoFa(1, 10),
        stato: StatoCalendario.fatto,
        fasciaOrariaId: 'f1',
        dataCreazione: giornoFa(0, 8),
        updatedAt: giornoFa(2, 12),
      ),
    ];
    final c = container(dati: dati);
    addTearDown(c.dispose);
    await apri(tester, c);

    // Default: data appuntamento decrescente → la visita di ieri (10:00)
    // viene prima di quella di tre giorni fa (09:00).
    expect(
      tester.getTopLeft(find.text('10:00')).dy,
      lessThan(tester.getTopLeft(find.text('09:00')).dy),
      reason: 'di default ordina per data appuntamento, dal più recente',
    );

    // Cambia criterio dal menu in AppBar. Si tocca la voce intera (non il
    // solo testo, che non è l'obiettivo dell'hit test).
    await tester.tap(find.byIcon(Icons.sort_rounded));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(
        CheckedPopupMenuItem<OrdinamentoStorico>,
        'Data ultima modifica',
      ),
    );
    await tester.pumpAndSettle();

    // `updatedAt` decrescente → la visita toccata oggi (09:00) viene prima di
    // quella toccata due giorni fa (10:00). È l'opposto della data
    // appuntamento e di `dataCreazione`: è la prova che conta `updatedAt`.
    expect(
      tester.getTopLeft(find.text('09:00')).dy,
      lessThan(tester.getTopLeft(find.text('10:00')).dy),
      reason: 'con "Data ultima modifica" conta l\'ultimo timestamp (updatedAt)',
    );
    // E l'intestazione di giorno parla dell'ultima scrittura, non della visita.
    expect(find.textContaining('Aggiornati'), findsWidgets);

    // La data della visita deve restare leggibile accanto all'ora: ogni riga
    // mostra sotto l'orario la data dell'appuntamento in gg/mm.
    final dataVisita = giornoFa(3, 9);
    final etichettaData =
        '${dataVisita.day.toString().padLeft(2, '0')}/'
        '${dataVisita.month.toString().padLeft(2, '0')}';
    expect(find.text(etichettaData), findsOneWidget);
  });

  testWidgets('a 414px (iPhone 11) i tre totali stanno su una riga sola',
      (tester) async {
    if (!await caricaRoboto()) {
      markTestSkipped(
        'Roboto non disponibile (FLUTTER_ROOT assente): senza il font reale '
        'Ahem falserebbe le misure.',
      );
      return;
    }
    tester.view.physicalSize = const Size(414, 896);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final c = container();
    addTearDown(c.dispose);
    await apri(tester, c);

    // L'etichetta corta del terzo totale.
    expect(find.text('Prossimi'), findsOneWidget);

    final effettuati =
        tester.getCenter(find.byKey(const Key('totale-effettuati')));
    final annullati =
        tester.getCenter(find.byKey(const Key('totale-annullati')));
    final prossimi =
        tester.getCenter(find.byKey(const Key('totale-concordati')));
    expect(annullati.dy, moreOrLessEquals(effettuati.dy, epsilon: 0.5),
        reason: 'Annullati è sulla stessa riga di Effettuati');
    expect(prossimi.dy, moreOrLessEquals(effettuati.dy, epsilon: 0.5),
        reason: 'Prossimi è sulla stessa riga degli altri due totali');
  });
}
