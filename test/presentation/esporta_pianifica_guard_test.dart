import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/filtri_pianifica_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/preferenze_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/screens/prossimi_appuntamenti_screen.dart';

/// Regressione: il pulsante "Esporta in Excel" di Pianifica non deve poter
/// avviare due esportazioni con due tocchi ravvicinati. Su web ogni
/// esportazione fa un `FileSaver.saveFile` (un click su un'ancora) e due
/// partenze producono **due file identici** — il doppio download segnalato.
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
    distrettoId: 1,
    zonaId: 'z1',
  );

  final appuntamento = CalendarioAppuntamento(
    id: 'a1',
    medicoId: 'm1',
    data: DateTime.now().add(const Duration(days: 2)),
    stato: StatoCalendario.concordato,
    fasciaOrariaId: 'f1',
  );

  testWidgets('un secondo tocco non fa partire una seconda esportazione',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = ProviderContainer(overrides: [
      calendarioProvider.overrideWith((ref) async => [appuntamento]),
      mediciProvider.overrideWith((ref) async => [medico]),
      fasceOrarieProvider.overrideWith((ref) async => [fascia]),
      specializzazioneProvider.overrideWith(
        (ref) async => const [
          Specializzazione(id: 's1', nome: 'Cardio', icona: Icons.favorite),
        ],
      ),
    ]);
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: ProssimiAppuntamentiScreen()),
    ));
    await tester.pumpAndSettle();

    // Con il flag alzato il pulsante è disabilitato: è la difesa contro il
    // secondo tocco. (Il download vero non è testabile: `FileSaver` tocca il
    // filesystem/browser.)
    c.read(esportazioneInCorsoProvider.notifier).state = true;
    await tester.pump();

    final bottone = tester.widget<IconButton>(
      find
          .descendant(
            of: find.byType(AppBar),
            matching: find.byType(IconButton),
          )
          .at(2),
    );
    expect(bottone.onPressed, isNull,
        reason: 'durante l\'esportazione il pulsante non risponde');
  });

  testWidgets('a esportazione finita il pulsante torna attivo', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = ProviderContainer(overrides: [
      calendarioProvider.overrideWith((ref) async => [appuntamento]),
      mediciProvider.overrideWith((ref) async => [medico]),
      fasceOrarieProvider.overrideWith((ref) async => [fascia]),
      specializzazioneProvider.overrideWith(
        (ref) async => const [
          Specializzazione(id: 's1', nome: 'Cardio', icona: Icons.favorite),
        ],
      ),
    ]);
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: ProssimiAppuntamentiScreen()),
    ));
    await tester.pumpAndSettle();

    IconButton bottoneExport() => tester.widget<IconButton>(
          find
              .descendant(
                of: find.byType(AppBar),
                matching: find.byType(IconButton),
              )
              .at(2),
        );

    // Stato iniziale: attivo.
    expect(bottoneExport().onPressed, isNotNull);

    // Durante: disabilitato.
    c.read(esportazioneInCorsoProvider.notifier).state = true;
    await tester.pump();
    expect(bottoneExport().onPressed, isNull);

    // Finita: di nuovo attivo (il flag si abbassa nel `finally`).
    c.read(esportazioneInCorsoProvider.notifier).state = false;
    await tester.pump();
    expect(bottoneExport().onPressed, isNotNull);
  });
}
