import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/screens/medico_edit_screen.dart';

/// Regressione:
///
/// 1. l'eliminazione del medico sta nell'icona cestino in alto a destra (non
///    più sotto il "Salva") e chiede SEMPRE conferma;
/// 2. uscendo dalla scheda con modifiche non salvate (fasce o anagrafica) si
///    chiede conferma: le fasce restano in memoria fino al "Salva" finale.
void main() {
  final medico = Medico(
    id: 'm1',
    nome: 'Rossi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
  );

  const fascia = FasciaOraria(
    id: 'f1',
    idMedico: 'm1',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 1,
    zonaId: 'z1',
    idArea: 'A001',
    indirizzo: 'Via Vecchia',
  );

  Widget schermata(ProviderContainer container) => UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: MedicoEditScreen(medico: medico)),
      );

  /// Monta la scheda **sopra** una pagina ospite, così il back la rimuove
  /// davvero: sulla route radice un pop non toglierebbe nulla e il test
  /// "senza modifiche si chiude" non potrebbe distinguere i due casi.
  Future<void> apriScheda(WidgetTester tester, ProviderContainer c) async {
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        navigatorKey: navKey,
        home: const Scaffold(body: Center(child: Text('Lista'))),
      ),
    ));
    navKey.currentState!.push(
      MaterialPageRoute(builder: (_) => MedicoEditScreen(medico: medico)),
    );
    await tester.pumpAndSettle();
  }

  ProviderContainer container() {
    return ProviderContainer(overrides: [
      fasceOrarieMedicoProvider.overrideWith((ref, id) async => const [fascia]),
      specializzazioneProvider.overrideWith(
        (ref) async => const [
          Specializzazione(id: 's1', nome: 'Cardio', icona: Icons.abc),
        ],
      ),
      // Servono alla schermata dello storico aperta dal pulsante in AppBar.
      calendarioProvider.overrideWith((ref) async => const []),
      mediciProvider.overrideWith((ref) async => [medico]),
      fasceOrarieProvider.overrideWith((ref) async => const [fascia]),
      zoneProvider.overrideWith((ref) async => const []),
      distrettoProvider.overrideWith((ref) async => const []),
      areaProvider.overrideWith((ref) async => const []),
    ]);
  }

  void schermoLargo(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('il cestino è in app bar, non sotto il Salva, e chiede conferma',
      (tester) async {
    schermoLargo(tester);
    final c = container();
    addTearDown(c.dispose);

    await tester.pumpWidget(schermata(c));
    await tester.pumpAndSettle();

    // In app bar.
    final cestino = find.descendant(
      of: find.byType(AppBar),
      matching: find.byIcon(Icons.delete_outline),
    );
    expect(cestino, findsOneWidget);
    expect(find.text('Elimina Medico'), findsNothing,
        reason: 'il vecchio tasto sotto il Salva è stato rimosso');

    await tester.tap(cestino);
    await tester.pumpAndSettle();

    // Conferma: senza risposta non succede nulla.
    expect(find.text('Confermi l\'eliminazione?'), findsOneWidget);
    await tester.tap(find.text('Annulla'));
    await tester.pumpAndSettle();

    expect(find.byType(MedicoEditScreen), findsOneWidget,
        reason: 'annullando la conferma la scheda resta aperta');
  });

  testWidgets('il pulsante storico in AppBar apre la stessa schermata di '
      'Pianifica', (tester) async {
    schermoLargo(tester);
    final c = container();
    addTearDown(c.dispose);

    await tester.pumpWidget(schermata(c));
    await tester.pumpAndSettle();

    final storico = find.descendant(
      of: find.byType(AppBar),
      matching: find.byIcon(Icons.history_rounded),
    );
    expect(storico, findsOneWidget);

    await tester.tap(storico);
    await tester.pumpAndSettle();

    expect(find.text('AQUAVIS - Storico visite'), findsOneWidget);
    // L'intestazione riusa i dati del medico della scheda.
    expect(find.text('Rossi'), findsOneWidget);
  });

  testWidgets('uscire senza modifiche non chiede conferma', (tester) async {
    schermoLargo(tester);
    final c = container();
    addTearDown(c.dispose);

    await apriScheda(tester, c);

    // Back di sistema: nessuna modifica, la scheda si chiude senza avvisi.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Modifiche non salvate'), findsNothing);
    expect(find.byType(MedicoEditScreen), findsNothing,
        reason: 'senza modifiche il back deve chiudere la scheda');
  });

  testWidgets('uscire dopo una modifica alle fasce chiede conferma',
      (tester) async {
    schermoLargo(tester);
    final c = container();
    addTearDown(c.dispose);

    await apriScheda(tester, c);

    // Modifica la fascia senza premere "Salva". La scheda si apre diretta:
    // da qui l'orario non chiede più due orologi prima del dialogo, si cambia
    // dentro la scheda stessa.
    await tester.tap(find.byIcon(Icons.edit).first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Indirizzo'),
      'Modifica locale',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();

    // Back di sistema: deve comparire l'avviso.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Modifiche non salvate'), findsOneWidget);

    // "Continua a modificare" lascia la scheda aperta.
    await tester.tap(find.text('Continua a modificare'));
    await tester.pumpAndSettle();
    expect(find.byType(MedicoEditScreen), findsOneWidget);
  });

  testWidgets('uscire dopo una modifica all\'anagrafica chiede conferma',
      (tester) async {
    schermoLargo(tester);
    final c = container();
    addTearDown(c.dispose);

    await apriScheda(tester, c);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nome'),
      'Rossi Modificato',
    );
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Modifiche non salvate'), findsOneWidget);
  });
}
