import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/periodo_non_lavorativo.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/periodi_non_lavorativi_provider.dart';
import 'package:informatoreMS20/presentation/screens/report_screen.dart';
import 'package:informatoreMS20/presentation/widgets/report_charts.dart';

/// Regressione del Report: conta solo le visite `fatto` degli ultimi 12 mesi
/// di calendario, mostra il grafico per mese, la torta per distretto con le
/// quote, i primi 10 medici con la percentuale e le quattro colonne annuali
/// anche quando un anno è a zero.
void main() {
  /// I test Flutter usano Ahem (ogni carattere largo un em): per un controllo
  /// di layout reale serve Roboto dai font dell'SDK.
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

  final medicoRossi = Medico(
    id: 'm1',
    nome: 'Rossi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
  );
  final medicoBianchi = Medico(
    id: 'm2',
    nome: 'Bianchi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
  );

  final fascia12 = FasciaOraria(
    id: 'f1',
    idMedico: 'm1',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 12,
    zonaId: 'z1',
  );
  final fascia27 = FasciaOraria(
    id: 'f2',
    idMedico: 'm2',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 27,
    zonaId: 'z2',
  );

  final oggi = DateTime.now();
  final meseScorso = DateTime(oggi.year, oggi.month - 1, 15, 9);

  CalendarioAppuntamento app(
    String id,
    StatoCalendario stato, {
    String medicoId = 'm1',
    String? fasciaId = 'f1',
    required DateTime data,
  }) => CalendarioAppuntamento(
    id: id,
    medicoId: medicoId,
    data: data,
    stato: stato,
    fasciaOrariaId: fasciaId,
  );

  /// Cinque visite negli ultimi 12 mesi (3 Rossi nel mese corrente, 2
  /// Bianchi nel mese scorso), più una visita dell'anno scorso (fuori
  /// finestra ma dentro il grafico degli anni), un annullato e un concordato
  /// che non devono contare.
  List<CalendarioAppuntamento> datiTipici() => [
    // Tutte sul primo del mese: è sempre nel passato, a qualunque ora.
    app(
      'r1',
      StatoCalendario.fatto,
      data: DateTime(oggi.year, oggi.month, 1, 9),
    ),
    app(
      'r2',
      StatoCalendario.fatto,
      data: DateTime(oggi.year, oggi.month, 1, 10),
    ),
    app(
      'r3',
      StatoCalendario.fatto,
      data: DateTime(oggi.year, oggi.month, 1, 11),
    ),
    app(
      'b1',
      StatoCalendario.fatto,
      medicoId: 'm2',
      fasciaId: 'f2',
      data: meseScorso,
    ),
    app(
      'b2',
      StatoCalendario.fatto,
      medicoId: 'm2',
      fasciaId: 'f2',
      data: meseScorso.add(const Duration(hours: 1)),
    ),
    // Gennaio dell'anno scorso: mai nella finestra mobile di 12 mesi,
    // sempre nel grafico degli ultimi 4 anni.
    app(
      'vecchia',
      StatoCalendario.fatto,
      data: DateTime(oggi.year - 1, 1, 15, 9),
    ),
    app(
      'annullato',
      StatoCalendario.annullato,
      data: DateTime(oggi.year, oggi.month, 1, 12),
    ),
    app(
      'concordato',
      StatoCalendario.concordato,
      data: DateTime(oggi.year, oggi.month, 1, 13),
    ),
  ];

  ProviderContainer container({
    List<CalendarioAppuntamento>? dati,
    List<Medico>? medici,
    List<PeriodoNonLavorativo> periodi = const [],
  }) {
    return ProviderContainer(
      overrides: [
        calendarioProvider.overrideWith((ref) async => dati ?? datiTipici()),
        mediciProvider.overrideWith(
          (ref) async => medici ?? [medicoRossi, medicoBianchi],
        ),
        fasceOrarieProvider.overrideWith((ref) async => [fascia12, fascia27]),
        periodiNonLavorativiProvider.overrideWith((ref) async => periodi),
        distrettoProvider.overrideWith(
          (ref) async => const [
            Distretto(
              codice: 12,
              nrDistretto: 12,
              nome: 'Dodici',
              codiceAsl: 1,
            ),
            Distretto(
              codice: 27,
              nrDistretto: 27,
              nome: 'Ventisette',
              codiceAsl: 1,
            ),
          ],
        ),
      ],
    );
  }

  Future<void> apri(WidgetTester tester, ProviderContainer c) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: ReportScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder discendenteDi(Key chiave, String testo) =>
      find.descendant(of: find.byKey(chiave), matching: find.text(testo));

  /// Il testo di un widget che porta la chiave (per i valori chiave, dove il
  /// numero è il widget stesso e non un discendente).
  String testoDi(WidgetTester tester, Key chiave) =>
      tester.widget<Text>(find.byKey(chiave)).data!;

  testWidgets('il riepilogo conta solo le visite fatte negli ultimi 12 mesi', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final c = container();
    addTearDown(c.dispose);
    await apri(tester, c);

    // 5 visite: annullato e concordato esclusi, la visita dell'anno scorso
    // fuori dalla finestra mobile.
    expect(testoDi(tester, const Key('report-totale')), '5');
    expect(find.text('Visite 12 mesi'), findsOneWidget);
    expect(find.text('Media mensile'), findsOneWidget);
    expect(find.text('Media settimanale'), findsOneWidget);
    // Agosto non entra nel divisore: 5 visite / 11 mesi lavorativi → 0,5.
    expect(find.text('0,5'), findsOneWidget);
  });

  testWidgets('ferie fuori calendario e periodi di stop non entrano nel '
      'divisore delle medie', (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Due mesi interi di stop, scelti non di agosto (già escluso di suo):
    // i mesi attivi scendono a 9, quindi 5 / 9 → 0,6.
    final mesiDaEscludere = <DateTime>[];
    for (var i = 2; mesiDaEscludere.length < 2; i++) {
      final m = DateTime(oggi.year, oggi.month - i, 1);
      if (m.month == 8) continue;
      mesiDaEscludere.add(m);
    }
    final c = container(
      periodi: [
        for (var i = 0; i < mesiDaEscludere.length; i++)
          PeriodoNonLavorativo(
            id: 'p$i',
            dataInizio: mesiDaEscludere[i],
            dataFine: DateTime(
              mesiDaEscludere[i].year,
              mesiDaEscludere[i].month + 1,
              0,
            ),
          ),
      ],
    );
    addTearDown(c.dispose);
    await apri(tester, c);

    expect(testoDi(tester, const Key('report-totale')), '5');
    expect(find.text('0,6'), findsOneWidget,
        reason: 'i mesi di stop non devono contare nel divisore');
  });

  testWidgets('il grafico per mese ha 12 colonne con i conteggi giusti', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final c = container();
    addTearDown(c.dispose);
    await apri(tester, c);

    final inizio = DateTime(oggi.year, oggi.month - 11, 1);
    // La prima e l'ultima colonna della finestra esistono sempre, anche a zero.
    expect(
      find.byKey(Key('report-mese-${inizio.year}-${inizio.month}')),
      findsOneWidget,
    );
    expect(
      find.byKey(Key('report-mese-${oggi.year}-${oggi.month}')),
      findsOneWidget,
    );

    // Conteggi: 3 nel mese corrente, 2 nel precedente.
    expect(
      discendenteDi(Key('report-mese-${oggi.year}-${oggi.month}'), '3'),
      findsOneWidget,
    );
    final precedente = DateTime(oggi.year, oggi.month - 1, 1);
    expect(
      discendenteDi(
        Key('report-mese-${precedente.year}-${precedente.month}'),
        '2',
      ),
      findsOneWidget,
    );

    // Etichette dei mesi scritte in app, non via intl.
    expect(find.text('gen'), findsOneWidget);
    expect(find.text('dic'), findsOneWidget);
    expect(mesiBrevi.length, 12);
  });

  testWidgets('la torta per distretto mostra nomi, visite e percentuali', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final c = container();
    addTearDown(c.dispose);
    await apri(tester, c);

    expect(find.text('Dodici'), findsOneWidget);
    expect(find.text('Ventisette'), findsOneWidget);
    // 3/5 e 2/5: la legenda dice la quota, il colore non è l'unico canale.
    expect(
      discendenteDi(const Key('report-distretto-0'), '60,0%'),
      findsOneWidget,
    );
    expect(
      discendenteDi(const Key('report-distretto-1'), '40,0%'),
      findsOneWidget,
    );
    // Il centro della ciambella ripete il totale del periodo.
    expect(testoDi(tester, const Key('report-torta-totale')), '5');
  });

  testWidgets('la classifica è ordinata dal più visitato, con la percentuale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final c = container();
    addTearDown(c.dispose);
    await apri(tester, c);

    expect(
      discendenteDi(const Key('report-medico-1'), 'Rossi'),
      findsOneWidget,
    );
    expect(discendenteDi(const Key('report-medico-1'), '3'), findsOneWidget);
    expect(
      discendenteDi(const Key('report-medico-1'), '60,0%'),
      findsOneWidget,
    );
    expect(
      discendenteDi(const Key('report-medico-2'), 'Bianchi'),
      findsOneWidget,
    );
    expect(
      discendenteDi(const Key('report-medico-2'), '40,0%'),
      findsOneWidget,
    );
  });

  testWidgets('la classifica si ferma a 10 medici', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final medici = [
      for (var i = 0; i < 14; i++)
        Medico(
          id: 'm$i',
          nome: 'Medico $i',
          specializzazioneId: 's1',
          periodicitaGiorni: 30,
        ),
    ];
    final dati = [
      for (var i = 0; i < 14; i++)
        app(
          'v$i',
          StatoCalendario.fatto,
          medicoId: 'm$i',
          fasciaId: null,
          data: DateTime(oggi.year, oggi.month, 1, 9).add(Duration(hours: i)),
        ),
    ];
    final c = container(dati: dati, medici: medici);
    addTearDown(c.dispose);
    await apri(tester, c);

    expect(find.byKey(const Key('report-medico-10')), findsOneWidget);
    expect(find.byKey(const Key('report-medico-11')), findsNothing);
    // Un medico senza fascia risolve comunque al distretto della fascia
    // principale, e la somma delle percentuali resta 100%.
    expect(find.text('Senza distretto'), findsOneWidget);
  });

  testWidgets('il grafico per anno mostra sempre tutti e quattro gli anni', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final c = container();
    addTearDown(c.dispose);
    await apri(tester, c);

    final primoAnno = oggi.year - 3;
    for (var anno = primoAnno; anno <= oggi.year; anno++) {
      final colonna = Key('report-anno-$anno');
      expect(
        find.byKey(colonna),
        findsOneWidget,
        reason: 'la colonna $anno deve esserci anche a zero',
      );
      expect(discendenteDi(colonna, '$anno'), findsOneWidget);
    }
  });

  testWidgets('il grafico per anno conta le visite fuori dai 12 mesi', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final c = container();
    addTearDown(c.dispose);
    await apri(tester, c);

    // Anno corrente: 5 visite; anno scorso: 1 visita. A gennaio il "mese
    // scorso" è dicembre dell'anno prima, quindi le due visite di Bianchi
    // cadono nel conteggio dell'anno precedente.
    final corrente = oggi.month == 1 ? 3 : 5;
    final precedente = oggi.month == 1 ? 3 : 1;
    expect(
      discendenteDi(Key('report-anno-${oggi.year}'), '$corrente'),
      findsOneWidget,
    );
    expect(
      discendenteDi(Key('report-anno-${oggi.year - 1}'), '$precedente'),
      findsOneWidget,
    );
    // Il 2023 (o l'anno più vecchio della finestra) resta a zero.
    expect(
      discendenteDi(Key('report-anno-${oggi.year - 3}'), '0'),
      findsOneWidget,
    );
  });

  testWidgets('senza visite le schede restano leggibili e dicono "nessuna"', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final c = container(dati: const <CalendarioAppuntamento>[]);
    addTearDown(c.dispose);
    await apri(tester, c);

    expect(testoDi(tester, const Key('report-totale')), '0');
    expect(find.text('Nessuna visita nel periodo.'), findsOneWidget);
    expect(
      find.text('Nessuna visita effettuata negli ultimi 12 mesi.'),
      findsOneWidget,
    );
  });

  testWidgets('a 360px la pagina non trabocca', (tester) async {
    if (!await caricaRoboto()) {
      markTestSkipped(
        'Roboto non disponibile (FLUTTER_ROOT assente): senza il font reale '
        'Ahem falserebbe le misure.',
      );
      return;
    }
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final c = container();
    addTearDown(c.dispose);
    await apri(tester, c);

    // Scorre tutte le schede: l'overflow si manifesterebbe durante il build.
    for (var i = 0; i < 6; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -500));
      await tester.pumpAndSettle();
    }

    expect(tester.takeException(), isNull);
  });
}
