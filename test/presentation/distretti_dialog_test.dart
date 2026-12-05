import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/models/asl.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/presentation/providers/asl_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/screens/distretti_screen.dart';

/// Regressione: la scheda di gestione dei distretti ha DUE colonne scrivibili
/// — `nome` (breve, una riga) e `descrizione` (estesa, multi-riga) — entrambe
/// precompilate in modifica.
///
/// Il test copre anche il traboccamento: se la Column del dialog eccedesse
/// l'altezza disponibile, il `RenderFlex overflow` farebbe fallire il test da
/// solo, senza bisogno di un assert esplicito.
void main() {
  const descrizione = 'Zona Chiaia, Posillipo e San Ferdinando, con una '
      'descrizione lunga che deve restare leggibile per intero nel dialog.';

  const distretto = Distretto(
    codice: 7,
    nrDistretto: 3,
    nome: 'Zona Chiaia',
    descrizione: descrizione,
    codiceAsl: 1,
  );

  Future<void> apriModifica(WidgetTester tester) async {
    // Finestra larga: il dialog è dimensionato sul contenuto, quindi senza
    // spazio il caso "campo stretto" non sarebbe riprodotto fedelmente.
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          distrettoProvider.overrideWith((ref) => const [distretto]),
          aslProvider.overrideWith(
            (ref) => const [Asl(codice: 1, descrizione: 'ASL 1')],
          ),
        ],
        child: const MaterialApp(home: DistrettiScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.edit));
    await tester.pumpAndSettle();
  }

  testWidgets('in modifica ci sono sia Nome sia Descrizione, precompilati',
      (tester) async {
    await apriModifica(tester);

    expect(find.text('Modifica Distretto'), findsOneWidget);

    // Il codice è di sola lettura: si vede, non si tocca.
    expect(find.text('7'), findsOneWidget);

    final campoNome = tester.widget<TextField>(
      find.ancestor(of: find.text('Nome'), matching: find.byType(TextField)).first,
    );
    expect(campoNome.maxLines, 1, reason: 'il nome sta su una riga sola');

    final campoDescrizione = tester.widget<TextField>(
      find
          .ancestor(
            of: find.text('Descrizione'),
            matching: find.byType(TextField),
          )
          .first,
    );
    expect(campoDescrizione.minLines, 3,
        reason: 'la descrizione parte già alta');
    expect(campoDescrizione.maxLines, isNull,
        reason: 'la descrizione cresce con il testo');

    expect(find.text('Zona Chiaia'), findsOneWidget,
        reason: 'il campo nome è precompilato');
    expect(find.text(descrizione), findsOneWidget,
        reason: 'il campo descrizione è precompilato per intero');
  });
}