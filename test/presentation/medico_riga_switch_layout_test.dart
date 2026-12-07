import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/screens/medico_edit_screen.dart';

/// Periodicità e switch "Medico disattivato" stanno sulla stessa riga, e su
/// uno schermo stretto non traboccano.
void main() {
  testWidgets('a 360px la riga periodicità+switch non trabocca', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        fasceOrarieMedicoProvider.overrideWith((ref, id) async => const []),
        fasceOrarieProvider.overrideWith((ref) async => const []),
        specializzazioneProvider.overrideWith((ref) async => const []),
      ],
      child: MaterialApp(
        home: MedicoEditScreen(
          medico: const Medico(
            id: 'm1',
            nome: 'Rossi',
            specializzazioneId: 's1',
            periodicitaGiorni: 30,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    // Se la riga traboccasse, pumpAndSettle avrebbe già registrato l'errore
    // di rendering e il test fallirebbe. In più: entrambi i controlli
    // esistono sulla stessa riga.
    expect(find.text('Periodicità (giorni)'), findsOneWidget);
    final switchTile = find.widgetWithText(SwitchListTile, 'Medico disattivato');
    expect(switchTile, findsOneWidget);

    final yPeriodicita = tester.getCenter(find.text('Periodicità (giorni)')).dy;
    final ySwitch = tester.getCenter(switchTile).dy;
    expect((yPeriodicita - ySwitch).abs(), lessThan(40),
        reason: 'i due controlli devono stare sulla stessa riga');
  });
}
