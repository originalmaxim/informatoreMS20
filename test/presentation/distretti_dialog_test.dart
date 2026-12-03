import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/models/asl.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/presentation/providers/asl_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/screens/distretti_screen.dart';

/// Regressione: la descrizione di un distretto è lunga, e in un campo a una
/// riga sola non si legge (e nella lista resta comunque troncata).
///
/// Nel dialog di modifica il campo deve essere multi-riga: va a capo e cresce
/// con il testo, così la descrizione si legge per intero.
///
/// Il test copre anche il traboccamento: se la Column del dialog eccedesse
/// l'altezza disponibile, il `RenderFlex overflow` farebbe fallire il test da
/// solo, senza bisogno di un assert esplicito.
void main() {
  const descrizioneLunga =
      'Distretto con una descrizione molto lunga, che occupa più righe e deve '
      'restare leggibile per intero nel dialog di modifica senza essere '
      'tagliata o costretta su una riga sola.';

  const distretto = Distretto(
    codice: 7,
    nrDistretto: 3,
    descrizione: descrizioneLunga,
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

  testWidgets('in modifica la descrizione è multi-riga e si legge per intero',
      (tester) async {
    await apriModifica(tester);

    expect(find.text('Modifica Distretto'), findsOneWidget);

    // Il codice è di sola lettura: si vede, non si tocca.
    expect(find.text('7'), findsOneWidget);

    final campoDescrizione = tester.widget<TextField>(
      find
          .ancestor(
            of: find.text('Descrizione'),
            matching: find.byType(TextField),
          )
          .first,
    );

    expect(campoDescrizione.minLines, 4,
        reason: 'il campo descrizione deve partire già alto');
    expect(campoDescrizione.maxLines, isNull,
        reason: 'il campo descrizione deve crescere con il testo');
    expect(campoDescrizione.keyboardType, TextInputType.multiline);

    // La descrizione è nel campo per intero, non troncata.
    expect(find.text(descrizioneLunga), findsOneWidget);
  });
}
