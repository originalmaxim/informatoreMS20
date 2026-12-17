import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/screens/medico_edit_screen.dart';

/// Riepilogo delle fasce nella scheda medico e scheda di modifica della fascia.
///
/// Il riepilogo mette orario e giorni sulla **stessa** riga e sotto indirizzo e
/// zona, senza etichette: il distretto si sceglie nella scheda della fascia e
/// non si stampa nell'elenco (compariva sbagliato). La scheda di modifica si
/// apre diretta, senza i due orologi chiesti prima del dialogo: inizio e fine
/// si scelgono dentro, prima dei giorni; lo switch "Disattivata" sta accanto
/// all'area.
void main() {
  const medico = Medico(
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
    indirizzo: 'Via Roma 12',
    giorniSettimana: [GiornoSettimana.lunedi, GiornoSettimana.mercoledi],
  );

  /// Larghezza sufficiente: il tile con la Row orario + giorni non deve
  /// traboccare alla superficie di default del test (800x600 stretto per il
  /// menu espanso).
  void schermoLargo(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> apriScheda(WidgetTester tester) async {
    final container = ProviderContainer(overrides: [
      fasceOrarieMedicoProvider.overrideWith((ref, medicoId) async => const [fascia]),
      specializzazioneProvider.overrideWith(
        (ref) async => const [
          Specializzazione(id: 's1', nome: 'Cardio', icona: Icons.abc),
        ],
      ),
      distrettoProvider.overrideWith(
        (ref) async => const [
          Distretto(codice: 1, nrDistretto: 1, nome: 'Uno', codiceAsl: 1),
        ],
      ),
      zoneProvider.overrideWith(
        (ref) async => const [
          Zona(id: 'z1', nome: 'Zona Uno', coloreHex: '#FF0000'),
        ],
      ),
      areaProvider.overrideWith(
        (ref) async => const [Area(id: 'A001', nome: 'Area Uno')],
      ),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: MedicoEditScreen(medico: medico)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
      'il riepilogo mette i giorni accanto all\'orario, poi indirizzo e zona '
      'sulla stessa riga e non il distretto', (tester) async {
    schermoLargo(tester);
    await apriScheda(tester);

    expect(find.text('09:00 - 12:00'), findsOneWidget,
        reason: 'l\'orario nella riga di intestazione della fascia');
    expect(find.text('Lunedì, Mercoledì'), findsOneWidget,
        reason: 'i giorni stanno accanto all\'orario, non su una riga loro');
    expect(find.text('Via Roma 12 • Zona Uno'), findsOneWidget,
        reason: 'la seconda riga porta indirizzo e zona, senza etichette');

    expect(find.textContaining('Distretto'), findsNothing,
        reason: 'il distretto non si stampa più nel riepilogo');
    expect(find.textContaining('(principale)'), findsNothing);
    expect(find.textContaining('(nr='), findsNothing);
  });

  testWidgets('la scheda di modifica della fascia si apre senza orologi '
      'iniziali e mostra l\'intervallo prima dei giorni', (tester) async {
    schermoLargo(tester);
    await apriScheda(tester);

    await tester.tap(find.byIcon(Icons.edit).first);
    await tester.pumpAndSettle();

    expect(find.text('Fascia'), findsOneWidget,
        reason: 'il dialogo si apre subito, senza due orologi prima');
    expect(find.text('Inizio 09:00'), findsOneWidget);
    expect(find.text('Fine 12:00'), findsOneWidget);
    expect(find.text('Fascia segnaposto, non considerata nel calendario'),
        findsNothing,
        reason: 'lo switch resta con la sola label, accanto all\'area');
    expect(find.text('Disattivata'), findsOneWidget);

    // L'orologio si apre da dentro il dialogo, sull'ora attuale della fascia.
    await tester.tap(find.text('Inizio 09:00'));
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // Confermando, la fascia resta invariata e il dialogo si chiude.
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();
    expect(find.text('Fascia'), findsNothing);
    expect(find.text('09:00 - 12:00'), findsOneWidget);
  });

  testWidgets('cambiare l\'orario dentro la scheda aggiorna il riepilogo',
      (tester) async {
    schermoLargo(tester);
    await apriScheda(tester);

    await tester.tap(find.byIcon(Icons.edit).first);
    await tester.pumpAndSettle();

    // Inizio: si apre l'orologio dalla scheda e si scrive 10:30. I campi
    // orario sono quelli del picker: la scheda sotto ne ha altri suoi.
    await tester.tap(find.text('Inizio 09:00'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    final campiOra = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(campiOra.at(0), '10');
    await tester.enterText(campiOra.at(1), '30');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Inizio 10:30'), findsOneWidget,
        reason: 'l\'orario scelto resta nella scheda, senza riaprirla');

    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();
    expect(find.text('10:30 - 12:00'), findsOneWidget,
        reason: 'il riepilogo prende l\'orario scelto dentro la scheda');
  });
}
