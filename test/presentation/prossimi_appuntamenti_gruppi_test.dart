import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/screens/prossimi_appuntamenti_screen.dart';

/// Pianifica raggruppa i futuri per giorno e raccoglie i "Saltati" (concordati
/// o confermati con data passata e non ancora chiusi) sotto UNA sola
/// intestazione, anche se vengono da giorni diversi.
void main() {
  final oggi = DateTime.now().dateOnly;
  final ieri = oggi.subtract(const Duration(days: 1));
  final treGiorniFa = oggi.subtract(const Duration(days: 3));

  final medico = Medico(
    id: 'm1',
    nome: 'Dott. Luigi Verdi',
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
    indirizzo: 'Via Roma 1, Milano',
  );

  CalendarioAppuntamento app({
    required String id,
    required DateTime data,
    required StatoCalendario stato,
  }) => CalendarioAppuntamento(
    id: id,
    medicoId: 'm1',
    data: data,
    stato: stato,
    fasciaOrariaId: 'f1',
  );

  Widget build(List<CalendarioAppuntamento> apps) {
    return ProviderScope(
      overrides: [
        calendarioProvider.overrideWith((ref) async => apps),
        mediciProvider.overrideWith((ref) async => [medico]),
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
      ],
      child: const MaterialApp(home: ProssimiAppuntamentiScreen()),
    );
  }

  testWidgets('i Saltati stanno sotto UNA sola intestazione, non una per giorno',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      build([
        // Due saltati da giorni DIVERSI: devono finire nello stesso gruppo.
        app(
          id: 'a1',
          data: DateTime(ieri.year, ieri.month, ieri.day, 9, 0),
          stato: StatoCalendario.concordato,
        ),
        app(
          id: 'a2',
          data: DateTime(treGiorniFa.year, treGiorniFa.month, treGiorniFa.day, 10, 0),
          stato: StatoCalendario.confermato,
        ),
      ]),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);

    // Una sola intestazione "Saltati", non due (una per giorno).
    expect(find.text('Saltati'), findsOneWidget);
    expect(find.text('2'), findsOneWidget, reason: 'conteggio del gruppo');

    // Niente intestazioni di giorno: i saltati non si raggruppano per giorno.
    expect(find.text('Ieri'), findsNothing);

    // Ogni card porta la propria data, perché i giorni sono diversi.
    expect(find.text('${ieri.day.toString().padLeft(2, '0')}/'
        '${ieri.month.toString().padLeft(2, '0')}'), findsOneWidget);
    expect(
      find.text('${treGiorniFa.day.toString().padLeft(2, '0')}/'
          '${treGiorniFa.month.toString().padLeft(2, '0')}'),
      findsOneWidget,
    );
  });

  testWidgets('i futuri si raggruppano per giorno con intestazione Oggi/Domani',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final domani = oggi.add(const Duration(days: 1));
    await tester.pumpWidget(
      build([
        app(
          id: 'b1',
          data: DateTime(oggi.year, oggi.month, oggi.day, 9, 0),
          stato: StatoCalendario.concordato,
        ),
        app(
          id: 'b2',
          data: DateTime(domani.year, domani.month, domani.day, 11, 0),
          stato: StatoCalendario.concordato,
        ),
      ]),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Oggi'), findsOneWidget);
    expect(find.text('Domani'), findsOneWidget);
    // Nessun saltato in questo dataset.
    expect(find.text('Saltati'), findsNothing);
  });

  testWidgets('ogni card dice il tipo di appuntamento (stato)', (tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final domani = oggi.add(const Duration(days: 1));
    await tester.pumpWidget(
      build([
        app(
          id: 'c1',
          data: DateTime(oggi.year, oggi.month, oggi.day, 9, 0),
          stato: StatoCalendario.concordato,
        ),
        app(
          id: 'c2',
          data: DateTime(domani.year, domani.month, domani.day, 11, 0),
          stato: StatoCalendario.proposto,
        ),
      ]),
    );
    await tester.pumpAndSettle();

    // Regressione: dopo l'unificazione delle card lo stato era sparito da
    // Pianifica, lasciando solo l'intestazione del giorno (che non dice se
    // l'appuntamento è proposto, confermato o concordato).
    expect(find.text('Concordato'), findsOneWidget);
    expect(find.text('Proposto'), findsOneWidget);
  });

  testWidgets('in uno stesso giorno i proposti sono in ordine di orario',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Regressione: `calendarioProvider` restituisce i valori di una mappa e i
    // proposti nascono nell'ordine dei medici, non degli orari. Senza sort i
    // gruppi per giorno mostravano 11:00 prima di 08:30.
    await tester.pumpWidget(
      build([
        app(
          id: 'd1',
          data: DateTime(oggi.year, oggi.month, oggi.day, 11, 0),
          stato: StatoCalendario.proposto,
        ),
        app(
          id: 'd2',
          data: DateTime(oggi.year, oggi.month, oggi.day, 8, 30),
          stato: StatoCalendario.proposto,
        ),
        app(
          id: 'd3',
          data: DateTime(oggi.year, oggi.month, oggi.day, 9, 45),
          stato: StatoCalendario.concordato,
        ),
      ]),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Oggi'), findsOneWidget);

    double y(String testo) => tester.getTopLeft(find.text(testo)).dy;
    expect(y('08:30'), lessThan(y('09:45')),
        reason: '8:30 deve stare sopra le 9:45');
    expect(y('09:45'), lessThan(y('11:00')),
        reason: '9:45 deve stare sopra le 11:00');
  });
}
