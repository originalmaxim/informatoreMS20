import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/screens/medico_edit_screen.dart';

/// Specializzazione, periodo e switch "Disattivo" stanno sulla stessa riga, e
/// su uno schermo stretto non traboccano.
void main() {
  testWidgets('a 360px la riga specializzazione+periodo+switch non trabocca',
      (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        fasceOrarieMedicoProvider.overrideWith((ref, id) async => const []),
        fasceOrarieProvider.overrideWith((ref) async => const []),
        specializzazioneProvider.overrideWith(
          (ref) async => const [
            Specializzazione(id: 's1', nome: 'Cardiologia', icona: Icons.abc),
          ],
        ),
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
    // di rendering e il test fallirebbe. In più: i tre controlli esistono
    // sulla stessa riga.
    final ySpecializzazione =
        tester.getCenter(find.text('Specializzazione')).dy;
    final yPeriodo = tester.getCenter(find.text('Periodo giorni')).dy;
    final ySwitch = tester.getCenter(find.text('Disattivo')).dy;
    expect((ySpecializzazione - yPeriodo).abs(), lessThan(40),
        reason: 'specializzazione e periodo sulla stessa riga');
    expect((yPeriodo - ySwitch).abs(), lessThan(40),
        reason: 'lo switch deve stare sulla stessa riga');
  });
}
