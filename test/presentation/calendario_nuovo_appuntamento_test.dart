import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/widgets/date_field.dart';
import 'package:informatoreMS20/presentation/widgets/nuovo_appuntamento_dialog.dart';

/// Il Calendario apre lo stesso dialog di Gestisci passando `dataIniziale`:
/// la data del giorno toccato deve essere già compilata e restare
/// modificabile dal campo "Data".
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

  testWidgets('la data del giorno arriva già compilata', (tester) async {
    final giorno = DateTime(2026, 12, 15);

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
    // caricamento, che è un'animazione senza fine e non si assesta mai.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Nuovo appuntamento'), findsOneWidget);
    // Il campo Data mostra il giorno scelto, non "Seleziona data".
    expect(find.text('Seleziona data'), findsNothing);
    expect(find.byType(DateField), findsOneWidget);
    // La data formattata all'italiana è quella del giorno passato.
    expect(find.textContaining('15'), findsWidgets);
  });

  testWidgets('il campo data è modificabile: si può svuotare', (tester) async {
    final giorno = DateTime(2026, 12, 15);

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
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // Il campo ha la × di svuotamento solo quando la data è compilata.
    expect(find.byTooltip('Svuota'), findsOneWidget);
    await tester.tap(find.byTooltip('Svuota'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Seleziona data'), findsOneWidget);
  });
}
