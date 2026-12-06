import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/screens/appuntamenti_concordati_screen.dart';

/// Regressione: nel dialog "Nuovo appuntamento" di Gestisci, dopo aver scelto
/// il medico la tendina "Fascia oraria" non compariva — al suo posto restava
/// una barra di caricamento finché non si sceglieva la data, e solo allora la
/// fascia si disegnava.
///
/// Causa: `fasceOrarieMedicoProvider` veniva letto con `ref.watch` dentro lo
/// `StatefulBuilder` del dialog, cioè fuori dal build della schermata. La
/// sottoscrizione faceva ricostruire la schermata, non il dialog: quando le
/// fasce arrivavano il dialog non si ridisegnava, e serviva un altro
/// `setStateDialog` (la scelta della data) per farlo.
///
/// La correzione legge il provider dentro un `Consumer`, che si ricostruisce
/// da solo quando i dati arrivano.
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

  Widget build(Future<List<FasciaOraria>> fasce) {
    return ProviderScope(
      overrides: [
        calendarioProvider.overrideWith(
          (ref) async => <CalendarioAppuntamento>[],
        ),
        mediciProvider.overrideWith((ref) async => [medico]),
        fasceOrarieMedicoProvider.overrideWith((ref, medicoId) => fasce),
        specializzazioneProvider.overrideWith(
          (ref) async => const [
            Specializzazione(id: 's1', nome: 'Cardiologia', icona: Icons.favorite),
          ],
        ),
        fasceOrarieProvider.overrideWith((ref) async => [fascia]),
        distrettoProvider.overrideWith(
          (ref) async => const [
            Distretto(
              codice: 7,
              nrDistretto: 7,
              nome: 'Milano Centro',
              codiceAsl: 1,
            ),
          ],
        ),
        areaProvider.overrideWith(
          (ref) async => const [Area(id: 'A001', nome: 'Milano Nord')],
        ),
        zoneProvider.overrideWith((ref) async => const []),
      ],
      child: const MaterialApp(home: AppuntamentiConcordatiScreen()),
    );
  }

  testWidgets('scelto il medico, la tendina fascia compare senza toccare la data',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Le fasce arrivano solo quando lo decidiamo noi: replica la finestra in
    // cui il dialog è già aperto con il medico scelto e i dati non ci sono.
    final completer = Completer<List<FasciaOraria>>();

    await tester.pumpWidget(build(completer.future));
    await tester.pumpAndSettle();

    // Apre "Nuovo appuntamento" (icona + nella AppBar).
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('Nuovo appuntamento'), findsOneWidget);

    // Sceglie il medico dal selettore.
    await tester.tap(find.text('Seleziona medico'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dott. Luca Verdi'));
    // Niente `pumpAndSettle`: la barra di caricamento è un'animazione senza
    // fine, quindi non "si assesta" mai. Bastano alcuni pump per chiudere il
    // selettore e ricostruire il dialog.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // Le fasce non sono ancora arrivate: barra di caricamento, nessuna tendina.
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);

    // Arrivano le fasce: la tendina deve comparire da sola, senza nessun altro
    // tocco (in particolare senza scegliere la data).
    completer.complete([fascia]);
    await tester.pump();
    await tester.pump();

    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget,
        reason: 'la tendina fascia deve comparire appena arrivano le fasce');
    expect(find.byType(LinearProgressIndicator), findsNothing);
    // È il campo giusto: l'etichetta è quella della fascia.
    expect(find.text('Fascia oraria *'), findsOneWidget);
  });
}
