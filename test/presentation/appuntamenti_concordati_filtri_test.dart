import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/asl_selezionate_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretti_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/stati_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_selezionate_provider.dart';
import 'package:informatoreMS20/presentation/screens/appuntamenti_concordati_screen.dart';
import 'package:informatoreMS20/presentation/widgets/triple_filter_row.dart';

/// Regressione: "Gestisci" usa gli stessi filtri di "Pianifica"
/// (Distretti/Zone/Aree/Stato, dagli stessi provider condivisi) e li applica
/// alla lista, che resta raggruppata per giorno. La ricerca libera in alto e i
/// chip dell'intervallo date restano.
void main() {
  final medico = Medico(
    id: 'm1',
    nome: 'Dott. Luca Verdi',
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
    idArea: 'A001',
    struttura: 'Poliambulatorio Centrale',
    indirizzo: 'Via Marconi 128',
  );

  final oggi = DateTime.now();
  final app = CalendarioAppuntamento(
    id: 'a1',
    medicoId: 'm1',
    data: DateTime(oggi.year, oggi.month, oggi.day, 9, 30),
    stato: StatoCalendario.concordato,
    fasciaOrariaId: 'f1',
  );

  // Proposta dello scheduler sullo stesso giorno: Gestisci deve ignorarla,
  // sia in lista sia nel combo del filtro stato.
  final proposto = CalendarioAppuntamento(
    id: 'p1',
    medicoId: 'm1',
    data: DateTime(oggi.year, oggi.month, oggi.day, 16, 0),
    stato: StatoCalendario.proposto,
    fasciaOrariaId: 'f1',
  );

  Widget build({List<Override> extra = const []}) {
    return ProviderScope(
      overrides: [
        calendarioProvider.overrideWith((ref) async => [app, proposto]),
        mediciProvider.overrideWith((ref) async => [medico]),
        specializzazioneProvider.overrideWith(
          (ref) async => const [
            Specializzazione(id: 's1', nome: 'Cardiologia', icona: Icons.favorite),
          ],
        ),
        fasceOrarieProvider.overrideWith((ref) async => [fascia]),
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
        areaProvider.overrideWith(
          (ref) async => const [Area(id: 'A001', nome: 'Milano Nord')],
        ),
        zoneProvider.overrideWith((ref) async => const []),
        ...extra,
      ],
      child: const MaterialApp(home: AppuntamentiConcordatiScreen()),
    );
  }

  testWidgets('la schermata monta la riga filtri di Pianifica', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build());
    await tester.pumpAndSettle();

    expect(find.byType(TripleFilterRow), findsOneWidget);
    // La ricerca libera resta in alto, coi filtri sotto.
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Cerca medico, struttura, indirizzo...'), findsOneWidget);

    // I chip dell'intervallo date restano, accanto ai filtri condivisi.
    expect(find.text('Da oggi'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Oggi'), findsOneWidget);

    // La lista resta raggruppata per giorno: "Oggi" compare due volte, una nel
    // chip del range e una nell'intestazione del gruppo.
    expect(find.text('Oggi'), findsNWidgets(2));
    expect(find.text('Dott. Luca Verdi'), findsOneWidget);
  });

  testWidgets('il filtro zona di Pianifica svuota la lista', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      build(
        extra: [
          // Zona a cui il medico NON appartiene (la sua fascia principale è z1).
          zoneSelezionateProvider.overrideWith(
            (ref) => ZoneSelezionateNotifier()..replaceAll({'z9'}),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dott. Luca Verdi'), findsNothing,
        reason: 'il filtro zona deve escludere il medico, come in Pianifica');
    expect(find.text('Nessun appuntamento trovato'), findsOneWidget);
    expect(find.text('Reset filtri'), findsOneWidget);
  });

  testWidgets('senza stato selezionato la lista non nasconde nulla',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build());
    await tester.pumpAndSettle();

    expect(find.text('Dott. Luca Verdi'), findsOneWidget,
        reason: 'set di stati vuoto = nessun filtro esplicito');
  });

  testWidgets('il filtro stato seleziona solo gli stati scelti', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Uno stato diverso da quello dell'appuntamento (concordato): sparisce.
    await tester.pumpWidget(
      build(
        extra: [
          statiSelezionatiProvider.overrideWith(
            (ref) => StatiSelezionatiNotifier()
              ..replaceAll({StatoCalendario.annullato}),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dott. Luca Verdi'), findsNothing);
    expect(find.text('Nessun appuntamento trovato'), findsOneWidget);
  });

  testWidgets('i proposti non compaiono in Gestisci', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build());
    await tester.pumpAndSettle();

    // Il concordato c'è, il proposto dello stesso giorno no.
    expect(find.text('09:30'), findsOneWidget);
    expect(find.text('16:00'), findsNothing);
    expect(find.text('Proposto'), findsNothing);
  });

  testWidgets('il combo del filtro stato non offre "Proposto"', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build());
    await tester.pumpAndSettle();

    // Apre il dialog del filtro stato (primo campo con etichetta "Stato").
    await tester.tap(find.text('Stato'));
    await tester.pumpAndSettle();

    // Solo le voci del dialog: dietro c'è la card col chip "Concordato".
    Finder nelDialog(String testo) => find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(testo),
        );
    expect(nelDialog('Confermato'), findsOneWidget);
    expect(nelDialog('Concordato'), findsOneWidget);
    expect(nelDialog('Fatto'), findsOneWidget);
    expect(nelDialog('Annullato'), findsOneWidget);
    expect(nelDialog('Proposto'), findsNothing);

    // "Applica" senza selezioni lascia la lista com'era (più il proposto,
    // che resta escluso a monte).
    await tester.tap(nelDialog('Applica'));
    await tester.pumpAndSettle();
    expect(find.text('09:30'), findsOneWidget);
    expect(find.text('16:00'), findsNothing);
  });

  testWidgets('un "proposto" selezionato in Pianifica non lo fa ricomparire',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      build(
        extra: [
          // Selezione rimasta dal provider condiviso con Pianifica.
          statiSelezionatiProvider.overrideWith(
            (ref) => StatiSelezionatiNotifier()
              ..replaceAll({StatoCalendario.proposto}),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // Anche filtrando su `proposto` la lista resta vuota: in Gestisci i
    // proposti non esistono. Lo stato vuoto offre il reset.
    expect(find.text('16:00'), findsNothing);
    expect(find.text('Nessun appuntamento trovato'), findsOneWidget);
    expect(find.text('Reset filtri'), findsOneWidget);
  });

  testWidgets('il filtro ASL esclude il medico di un\'altra ASL',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Il medico è in ASL 1: selezionare la ASL 2 lo esclude.
    await tester.pumpWidget(
      build(
        extra: [
          aslSelezionateProvider.overrideWith(
            (ref) => AslSelezionateNotifier()..replaceAll({2}),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dott. Luca Verdi'), findsNothing);
    expect(find.text('Nessun appuntamento trovato'), findsOneWidget);
  });

  testWidgets('il filtro ASL giusto lascia la riga', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      build(
        extra: [
          aslSelezionateProvider.overrideWith(
            (ref) => AslSelezionateNotifier()..replaceAll({1}),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Dott. Luca Verdi'), findsOneWidget);
  });

  testWidgets('il filtro distretto usa la fascia principale del medico',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      build(
        extra: [
          // Distretto sbagliato: il medico sta nel distretto 7.
          distrettiSelezionatiProvider.overrideWith(
            (ref) => DistrettiSelezionatiNotifier()..replaceAll({99}),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dott. Luca Verdi'), findsNothing);
    expect(find.text('Nessun appuntamento trovato'), findsOneWidget);
  });
}
