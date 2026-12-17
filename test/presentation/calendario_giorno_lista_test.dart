import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
import 'package:informatoreMS20/presentation/screens/calendario_mese_screen.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_riga.dart';
import 'package:table_calendar/table_calendar.dart';

/// Regressione del Calendario:
/// - toccare un giorno NON apre più il dialog: seleziona soltanto il giorno;
/// - la lista del giorno usa la riga compatta di Gestisci;
/// - al posto della ricerca medico c'è un pulsante largo "Aggiungi al
///   gg/mm/aaaa" che apre "Nuovo appuntamento" sul giorno selezionato.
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

  // Appuntamento di oggi: è il giorno selezionato all'avvio della schermata.
  final oggi = DateTime.now();
  final app = CalendarioAppuntamento(
    id: 'a1',
    medicoId: 'm1',
    data: DateTime(oggi.year, oggi.month, oggi.day, 9, 30),
    stato: StatoCalendario.concordato,
    fasciaOrariaId: 'f1',
  );

  Widget build() {
    return ProviderScope(
      overrides: [
        calendarioProvider.overrideWith((ref) async => [app]),
        mediciProvider.overrideWith((ref) async => [medico]),
        specializzazioneProvider.overrideWith(
          (ref) async => const [
            Specializzazione(id: 's1', nome: 'Cardiologia', icona: Icons.favorite),
          ],
        ),
        fasceOrarieProvider.overrideWith((ref) async => [fascia]),
        zoneProvider.overrideWith(
          (ref) async => const [
            Zona(id: 'z1', nome: 'Zona Nord', coloreHex: '#0066CC'),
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
      ],
      child: const MaterialApp(home: CalendarioMeseScreen()),
    );
  }

  Future<void> pompa(WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(build());
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  String dataOggi() {
    final gg = oggi.day.toString().padLeft(2, '0');
    final mm = oggi.month.toString().padLeft(2, '0');
    return '$gg/$mm/${oggi.year}';
  }

  testWidgets('i giorni della settimana sono in italiano e partono dal '
      'lunedì', (tester) async {
    await pompa(tester);

    // Le iniziali, in ordine di riga: lunedì → domenica.
    final calendario = find.byWidgetPredicate((w) => w is TableCalendar);
    expect(calendario, findsOneWidget);

    final testo = tester.widget(calendario) as TableCalendar;
    expect(testo.startingDayOfWeek, StartingDayOfWeek.monday);

    // La riga delle iniziali: sette lettere, con "L" come prima colonna.
    for (final iniziale in ['L', 'M', 'M', 'G', 'V', 'S', 'D']) {
      expect(find.text(iniziale), findsWidgets);
    }
    // Nessun nome inglese nella riga (sarebbe stato "Sun", "Mon", ...).
    expect(find.text('Sun'), findsNothing);
    expect(find.text('Mon'), findsNothing);

    // Titolo del mese in italiano, non "December 2026".
    const mesi = [
      'gennaio', 'febbraio', 'marzo', 'aprile', 'maggio', 'giugno',
      'luglio', 'agosto', 'settembre', 'ottobre', 'novembre', 'dicembre',
    ];
    final titolo = '${mesi[oggi.month - 1]} ${oggi.year}';
    expect(find.text(titolo), findsOneWidget,
        reason: 'titolo del mese: atteso "$titolo"');
  });

  testWidgets('la lista del giorno usa la riga compatta', (tester) async {
    await pompa(tester);

    expect(find.byType(AppuntamentoRigaCompatta), findsOneWidget);
    expect(find.text('Dott. Luca Verdi'), findsOneWidget);
    // La riga compatta porta indirizzo e zona, senza etichette, come in
    // Gestisci.
    expect(find.textContaining('Via Marconi 128'), findsOneWidget);
    expect(find.textContaining('Zona Nord'), findsOneWidget);
  });

  testWidgets('non c\'è più la ricerca medico', (tester) async {
    await pompa(tester);

    expect(find.byType(TextField), findsNothing);
    expect(find.text('Cerca medico per aggiungere...'), findsNothing);
  });

  testWidgets('il pulsante aggiungi mostra la data del giorno selezionato',
      (tester) async {
    await pompa(tester);

    final bottone = find.widgetWithText(FilledButton, 'Aggiungi al ${dataOggi()}');
    expect(bottone, findsOneWidget);

    await tester.tap(bottone);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.text('Nuovo appuntamento del ${dataOggi()}'),
      findsOneWidget,
    );
  });

  testWidgets('toccare un giorno non apre il dialog', (tester) async {
    await pompa(tester);

    // Un giorno diverso da oggi (il 15 del mese corrente): toccarlo deve
    // solo selezionarlo.
    final quindici = DateTime(oggi.year, oggi.month, 15);
    final cella = find.text('${quindici.day}').first;
    await tester.tap(cella);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(AlertDialog), findsNothing);
    // Nessun appuntamento il 15: lo stato vuoto invita al pulsante.
    expect(find.text('Nessun appuntamento'), findsOneWidget);
    // Il pulsante ora mostra la data del giorno toccato.
    expect(
      find.widgetWithText(
        FilledButton,
        'Aggiungi al ${quindici.day.toString().padLeft(2, '0')}/'
            '${quindici.month.toString().padLeft(2, '0')}/${quindici.year}',
      ),
      findsOneWidget,
    );
  });
}
