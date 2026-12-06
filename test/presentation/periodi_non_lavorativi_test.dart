import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/periodo_non_lavorativo.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/presentation/providers/periodi_non_lavorativi_provider.dart';
import 'package:informatoreMS20/presentation/screens/periodi_non_lavorativi_screen.dart';

/// Regressione della schermata "Periodi non lavorativi": l'elenco mostra gli
/// intervalli, e l'editor non lascia salvare una fine prima dell'inizio.
void main() {
  final ferie = PeriodoNonLavorativo(
    id: 'p1',
    dataInizio: DateTime(2026, 8, 10),
    dataFine: DateTime(2026, 8, 24),
    descrizione: 'Ferie di agosto',
  );

  Widget build(List<PeriodoNonLavorativo> periodi) {
    return ProviderScope(
      overrides: [
        periodiNonLavorativiProvider.overrideWith((ref) async => periodi),
        salvaPeriodoNonLavorativoProvider.overrideWith(
          (ref) => (PeriodoNonLavorativo p) async {
            return const WriteResult(mutationId: 'mut-1', synced: true);
          },
        ),
      ],
      child: const MaterialApp(home: PeriodiNonLavorativiScreen()),
    );
  }

  testWidgets('l\'elenco mostra descrizione e intervallo', (tester) async {
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build([ferie]));
    await tester.pumpAndSettle();

    expect(find.text('Ferie di agosto'), findsOneWidget);
    expect(find.text('10/08/2026 → 24/08/2026 · 15 giorni'), findsOneWidget);
  });

  testWidgets('senza periodi invita ad aggiungerne', (tester) async {
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build(const []));
    await tester.pumpAndSettle();

    expect(find.text('Nessun periodo di stop'), findsOneWidget);
    expect(find.text('Nuovo periodo'), findsOneWidget);
  });

  testWidgets('l\'editor non salva senza date', (tester) async {
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build(const []));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Nuovo periodo'));
    await tester.pumpAndSettle();

    expect(find.text('Seleziona inizio e fine'), findsOneWidget);
    final bottone = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Aggiungi'),
    );
    expect(bottone.onPressed, isNull,
        reason: 'senza date il salvataggio deve essere disabilitato');
  });
}
