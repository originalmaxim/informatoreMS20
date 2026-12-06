import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/widgets/nuovo_appuntamento_dialog.dart';

/// "Nuovo appuntamento" chiede solo medico e fascia; data, ora e annotazioni si
/// compilano nella finestra di dettaglio condivisa con Pianifica.
///
/// Il Calendario apre lo stesso dialog passando `dataIniziale`: la data del
/// giorno toccato deve arrivare già compilata nella finestra di dettaglio.
void main() {
  final medico = Medico(
    id: 'm1',
    nome: 'Dott. Luca Verdi',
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
    idArea: 'A001',
    struttura: 'Poliambulatorio Centrale',
    indirizzo: 'Via Marconi 128',
  );

  Widget build(Widget Function(BuildContext, WidgetRef) child) {
    return ProviderScope(
      overrides: [
        calendarioProvider.overrideWith(
          (ref) async => <CalendarioAppuntamento>[],
        ),
        mediciProvider.overrideWith((ref) async => [medico]),
        fasceOrarieMedicoProvider.overrideWith((ref, medicoId) async => [fascia]),
        // La finestra di dettaglio legge questi due: senza override tenterebbe
        // di andare sul backend reale dentro un widget test.
        fasceOrarieProvider.overrideWith((ref) async => [fascia]),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => child(context, ref),
          ),
        ),
      ),
    );
  }

  /// Apre "Nuovo appuntamento" e sceglie medico e fascia, poi tocca "Avanti".
  Future<void> apriDettaglio(WidgetTester tester, DateTime giorno) async {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      build((context, ref) {
        return ElevatedButton(
          onPressed: () => mostraNuovoAppuntamentoDialog(
            context,
            ref,
            dataIniziale: giorno,
          ),
          child: const Text('apri'),
        );
      }),
    );

    await tester.tap(find.text('apri'));
    // Niente `pumpAndSettle`: finché i medici non arrivano c'è la barra di
    // caricamento, che è un'animazione senza fine.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Nuovo appuntamento'), findsOneWidget);

    // Sceglie il medico dal selettore.
    await tester.tap(find.text('Seleziona medico'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('Dott. Luca Verdi'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // Sceglie la fascia dalla tendina.
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('09:00 – 12:00 (principale)').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Avanti'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('chiede solo medico e fascia, poi data e ora nel dettaglio',
      (tester) async {
    final giorno = DateTime(2026, 12, 15);
    await apriDettaglio(tester, giorno);

    expect(tester.takeException(), isNull);

    // Siamo nella finestra di dettaglio, non più nel popup di scelta: la
    // fascia scelta è già risolta e la data del giorno è compilata.
    expect(find.text('Poliambulatorio Centrale'), findsOneWidget);
    expect(find.text('Via Marconi 128'), findsOneWidget);
    expect(find.text('15/12/2026'), findsOneWidget);

    // Un appuntamento nuovo: niente Annulla/Effettuato, solo Conferma.
    expect(find.text('Conferma'), findsOneWidget);
    expect(find.text('Annulla appuntamento'), findsNothing);
    expect(find.text('Effettuato'), findsNothing);
  });

  testWidgets('la data proposta resta modificabile nella finestra',
      (tester) async {
    await apriDettaglio(tester, DateTime(2026, 12, 15));

    // Il campo "Data" della finestra è un InkWell con l'InputDecorator: si
    // tocca e si apre il date picker. L'etichetta nel picker cambia con la
    // localizzazione (il test non monta `flutter_localizations`), quindi si
    // chiude col tasto INDIETRO del sistema invece di cercare "Annulla".
    await tester.tap(find.text('15/12/2026'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);

    Navigator.of(
      tester.element(find.byType(DatePickerDialog)),
    ).pop();
    await tester.pumpAndSettle();
    expect(find.text('15/12/2026'), findsOneWidget);
  });
}
