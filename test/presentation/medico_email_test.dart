import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/screens/medico_edit_screen.dart';

/// Regressione della nuova colonna `medici.email`: il campo esiste solo nella
/// scheda di modifica del medico, parte dal valore salvato e viene riscritto
/// dal "Salva".
void main() {
  final medico = Medico(
    id: 'm1',
    nome: 'Rossi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
    email: 'vecchia@example.it',
  );

  testWidgets('la scheda medico mostra, modifica e salva l\'email',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    Medico? salvato;
    final container = ProviderContainer(
      overrides: [
        fasceOrarieMedicoProvider.overrideWith(
          (ref, id) async => const <FasciaOraria>[],
        ),
        specializzazioneProvider.overrideWith(
          (ref) async => const [
            Specializzazione(id: 's1', nome: 'Cardio', icona: Icons.favorite),
          ],
        ),
        distrettoProvider.overrideWith((ref) async => const <Distretto>[]),
        salvaMedicoProvider.overrideWith(
          (ref) => (Medico m) async {
            salvato = m;
            return const WriteResult(mutationId: 'mut-1', synced: true);
          },
        ),
      ],
    );
    addTearDown(container.dispose);

    // Scheda aperta sopra una pagina ospite: il pop finale dopo il salvataggio
    // deve avere una route da chiudere.
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          navigatorKey: navKey,
          home: const Scaffold(body: Center(child: Text('Lista'))),
        ),
      ),
    );
    navKey.currentState!.push(
      MaterialPageRoute(builder: (_) => MedicoEditScreen(medico: medico)),
    );
    await tester.pumpAndSettle();

    final campoEmail = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Email',
    );
    expect(campoEmail, findsOneWidget);
    expect(find.text('vecchia@example.it'), findsOneWidget);

    await tester.enterText(campoEmail, 'nuova@example.it');
    await tester.tap(find.text('Salva Modifiche'));
    await tester.pumpAndSettle();

    expect(salvato, isNotNull);
    expect(salvato!.email, 'nuova@example.it');
    expect(salvato!.nome, 'Rossi');
  });
}
