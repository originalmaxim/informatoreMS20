import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/widgets/triple_filter_row.dart';

/// Regressione: nella schermata Pianifica il tasto "Aree" apriva un dialog che
/// restava in caricamento per sempre.
///
/// Causa: l'`AsyncValue` del provider veniva catturato con `ref.watch` al
/// momento del tap, fuori dal build, e passato al dialog. In Pianifica la
/// tabella `aree` non era ancora stata letta, quindi il valore era
/// `AsyncLoading`; lo `StatefulBuilder` del dialog si ricostruiva solo su
/// `setState`, mai sui dati, e lo spinner non finiva più.
///
/// La correzione legge il provider *dentro* il dialog con un `Consumer`, che
/// si ricostruisce quando i dati arrivano.
void main() {
  testWidgets('il dialog dei filtri si popola quando i dati arrivano dopo il tap',
      (tester) async {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Provider che completa solo quando lo decidiamo noi: replica esattamente
    // la finestra in cui, in Pianifica, il dialog è già aperto e i dati no.
    final completer = Completer<List<Area>>();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          areaProvider.overrideWith((ref) => completer.future),
        ],
        child: const MaterialApp(
          home: Scaffold(body: TripleFilterRow()),
        ),
      ),
    );

    await tester.tap(find.text('Aree'));
    // Niente pumpAndSettle qui: lo spinner del dialog anima all'infinito e
    // farebbe scadere l'attesa. Si avanza a mano di quanto basta all'apertura.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Prima dei dati: lo spinner è visibile e il dialog è vivo.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // I dati arrivano DOPO l'apertura: il dialog deve accorgersene da solo.
    completer.complete(const [
      Area(id: 'A007', nome: 'Area Test Nord'),
    ]);
    // Pump a durata fissa, non pumpAndSettle: se il dialog resta bloccato lo
    // spinner anima all'infinito e pumpAndSettle scadrebbe con un timeout
    // generico, invece di far fallire l'assert qui sotto con il suo motivo.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(CircularProgressIndicator), findsNothing,
        reason: 'il dialog è rimasto in caricamento dopo l\'arrivo dei dati');
    expect(find.text('Area Test Nord'), findsOneWidget);
  });

  testWidgets('senza selezioni il campo non mostra il badge',
      (tester) async {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          areaProvider.overrideWith((ref) => const <Area>[]),
        ],
        child: const MaterialApp(
          home: Scaffold(body: TripleFilterRow(mostraFiltroStati: true)),
        ),
      ),
    );

    // Le caption dei quattro campi, incluso il nuovo filtro per stato.
    expect(find.text('Distretti'), findsOneWidget);
    expect(find.text('Zone'), findsOneWidget);
    expect(find.text('Aree'), findsOneWidget);
    expect(find.text('Stato'), findsOneWidget);

    // Nessun badge numerico finché non c'è una selezione.
    for (final n in ['1', '2', '3']) {
      expect(find.text(n), findsNothing,
          reason: 'badge "$n" visibile senza selezioni attive');
    }
  });
}
