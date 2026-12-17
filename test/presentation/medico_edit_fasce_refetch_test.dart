import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/screens/medico_edit_screen.dart';

/// Regressione: la scheda medico restava ferma sul valore **vecchio** delle
/// fasce quando veniva riaperta subito dopo un salvataggio.
///
/// Dopo il salvataggio `fasceOrarieMedicoProvider` viene invalidato ma, finché
/// la rilettura non finisce, Riverpod continua a esporre l'istantanea
/// precedente (`AsyncLoading` con `hasValue == true`). La schermata seminava
/// `_fasce` una volta sola, quando era vuota: copiava quel valore vecchio e
/// non lo aggiornava più quando il nuovo arrivava. La modifica all'indirizzo
/// di una fascia (disattivata o no) sembrava non essere stata salvata, e
/// ricompariva solo salvando una seconda volta.
void main() {
  final medico = Medico(
    id: 'm1',
    nome: 'Rossi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
  );

  const vecchio = FasciaOraria(
    id: 'f1',
    idMedico: 'm1',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 1,
    zonaId: 'z1',
    idArea: 'A001',
    indirizzo: 'Via Vecchia',
    isFittizia: true,
  );

  const nuovo = FasciaOraria(
    id: 'f1',
    idMedico: 'm1',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 1,
    zonaId: 'z1',
    idArea: 'A001',
    indirizzo: 'Via Vecchia x',
    isFittizia: true,
  );

  /// Indirizzi delle fasce mostrati a schermo (la card va espansa).
  ///
  /// Il riepilogo della card porta indirizzo e zona (senza etichette) su una
  /// riga: qui interessa la riga dei dettagli espansi, che è il solo indirizzo.
  List<String> indirizzi(WidgetTester tester) => tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data)
      .where((d) => d != null && d.startsWith('Indirizzo') && !d.contains('•'))
      .cast<String>()
      .toList();

  Future<void> espandi(WidgetTester tester) async {
    await tester.tap(find.byType(ExpansionTile).first);
    await tester.pumpAndSettle();
  }

  /// La card della fascia ha una Row che, alla superficie di default del test
  /// (800x600), trabocca: l'errore di rendering farebbe fallire il test. Su un
  /// dispositivo reale la larghezza è sufficiente.
  void schermoLargo(WidgetTester tester) {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  ProviderContainer containerCon({
    required Future<List<FasciaOraria>> Function() lettura,
  }) {
    return ProviderContainer(overrides: [
      fasceOrarieMedicoProvider.overrideWith((ref, medicoId) => lettura()),
      specializzazioneProvider.overrideWith(
        (ref) async => const [
          Specializzazione(id: 's1', nome: 'Cardio', icona: Icons.abc),
        ],
      ),
      distrettoProvider.overrideWith(
        (ref) async => const [
          Distretto(codice: 1, nrDistretto: 1, nome: 'Uno', codiceAsl: 1),
        ],
      ),
      zoneProvider.overrideWith(
        (ref) async => const [
          Zona(id: 'z1', nome: 'Zona Uno', coloreHex: '#FF0000'),
        ],
      ),
      areaProvider.overrideWith(
        (ref) async => const [Area(id: 'A001', nome: 'Area Uno')],
      ),
    ]);
  }

  Widget schermata(ProviderContainer container) => UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: MedicoEditScreen(medico: medico)),
      );

  testWidgets('riaperta durante la rilettura, quando la rilettura finisce '
      'mostra il valore nuovo', (tester) async {
    schermoLargo(tester);
    var lettura = 0;
    Completer<void>? seconda;

    final container = containerCon(lettura: () async {
      lettura++;
      if (lettura == 1) return const [vecchio];
      // La rilettura dopo l'invalidate resta in corso finché il test non la
      // sblocca: è la finestra in cui l'utente riapre la scheda.
      seconda ??= Completer<void>();
      await seconda!.future;
      return const [nuovo];
    });
    addTearDown(container.dispose);

    // Prima lettura completata: la cache contiene il valore vecchio.
    final sub = container.listen(fasceOrarieMedicoProvider('m1'), (_, __) {});
    await container.read(fasceOrarieMedicoProvider('m1').future);
    sub.close();

    // Salvataggio: il provider viene invalidato, la rilettura parte.
    container.invalidate(fasceOrarieMedicoProvider('m1'));

    // L'utente riapre la scheda mentre la rilettura è in corso.
    await tester.pumpWidget(schermata(container));
    await tester.pump();
    await espandi(tester);
    expect(indirizzi(tester), ['Indirizzo: Via Vecchia'],
        reason: 'durante la rilettura si mostra l\'istantanea precedente');

    // La rilettura finisce: la schermata deve seguire il nuovo valore.
    seconda!.complete();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(indirizzi(tester), ['Indirizzo: Via Vecchia x'],
        reason: 'la schermata deve applicare i dati arrivati dal server, '
            'invece di restare sul valore vecchio copiato all\'apertura');
  });

  testWidgets('una modifica non salvata non viene sovrascritta dal refetch',
      (tester) async {
    schermoLargo(tester);
    var lettura = 0;

    final container = containerCon(lettura: () async {
      lettura++;
      if (lettura == 1) return const [vecchio];
      // La rilettura arriva subito con un dato diverso: è il caso del
      // realtime o di un altro dispositivo che ha cambiato la stessa fascia.
      return const [nuovo];
    });
    addTearDown(container.dispose);

    final sub = container.listen(fasceOrarieMedicoProvider('m1'), (_, __) {});
    await container.read(fasceOrarieMedicoProvider('m1').future);
    sub.close();

    await tester.pumpWidget(schermata(container));
    await tester.pumpAndSettle();

    // L'utente modifica la fascia senza salvare. La scheda della fascia si
    // apre diretta: l'orario si cambia dentro, non con due orologi prima.
    await tester.tap(find.byIcon(Icons.edit).first);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Indirizzo'),
      'Modifica locale',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salva'));
    await tester.pumpAndSettle();
    await espandi(tester);
    expect(indirizzi(tester), ['Indirizzo: Modifica locale']);

    // Intanto arriva un refetch (realtime, un altro dispositivo): non deve
    // cancellare quello che l'utente ha appena scritto.
    container.invalidate(fasceOrarieMedicoProvider('m1'));
    await tester.pumpAndSettle();

    expect(lettura, 2, reason: 'la rilettura deve essere avvenuta davvero');
    expect(indirizzi(tester), ['Indirizzo: Modifica locale'],
        reason: 'le modifiche non salvate dell\'utente vincono sul refetch');
  });
}
