import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/presentation/providers/asl_selezionate_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/screens/medici_list_screen.dart';

/// L'elenco Medici mostra il filtro ASL (accanto a distretto/zona/area) e lo
/// applica sulla fascia principale del medico, come gli altri filtri.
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

  Widget build({required Set<int> asl}) {
    return ProviderScope(
      overrides: [
        mediciProvider.overrideWith((ref) async => [medico]),
        fasceOrarieProvider.overrideWith((ref) async => [fascia]),
        calendarioProvider
            .overrideWith((ref) async => const <CalendarioAppuntamento>[]),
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
        aslSelezionateProvider.overrideWith(
          (ref) => AslSelezionateNotifier()..replaceAll(asl),
        ),
      ],
      child: const MaterialApp(home: MediciListScreen()),
    );
  }

  testWidgets('il filtro ASL è visibile nell\'elenco Medici', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build(asl: const {}));
    await tester.pumpAndSettle();

    expect(find.text('ASL'), findsOneWidget);
    expect(find.text('Distretti'), findsOneWidget);
  });

  testWidgets('una ASL diversa esclude il medico, quella giusta lo lascia',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build(asl: {2}));
    await tester.pumpAndSettle();
    expect(find.text('Rossi'), findsNothing);
    expect(find.text('Nessun medico trovato'), findsOneWidget);
  });

  testWidgets('la ASL del distretto del medico lo lascia in elenco',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build(asl: {1}));
    await tester.pumpAndSettle();
    expect(find.text('Rossi'), findsOneWidget);
  });
}
