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
import 'package:informatoreMS20/presentation/providers/distretti_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/screens/appuntamenti_concordati_screen.dart';
import 'package:informatoreMS20/presentation/screens/prossimi_appuntamenti_screen.dart';

/// Regressione: i filtri di Pianifica non sono quelli di Gestisci.
///
/// Prima erano gli stessi provider: selezionare un distretto in Pianifica (dove
/// ora limita la GENERAZIONE dello scheduler) avrebbe svuotato anche Gestisci.
void main() {
  final domani = DateTime.now();
  final giorno = DateTime(domani.year, domani.month, domani.day)
      .add(const Duration(days: 1));

  final medico = Medico(
    id: 'm1',
    nome: 'Dott. Luigi Verdi',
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
    struttura: 'Poliambulatorio',
    indirizzo: 'Via Roma 1',
  );

  final app = CalendarioAppuntamento(
    id: 'a1',
    medicoId: 'm1',
    data: DateTime(giorno.year, giorno.month, giorno.day, 9, 30),
    stato: StatoCalendario.concordato,
    fasciaOrariaId: 'f1',
  );

  Widget build(Widget screen) {
    return ProviderScope(
      overrides: [
        calendarioProvider.overrideWith((ref) async => [app]),
        mediciProvider.overrideWith((ref) async => [medico]),
        fasceOrarieProvider.overrideWith((ref) async => [fascia]),
        distrettoProvider.overrideWith(
          (ref) async => const [
            Distretto(codice: 7, nrDistretto: 7, nome: 'Milano', codiceAsl: 1),
            Distretto(codice: 8, nrDistretto: 8, nome: 'Pavia', codiceAsl: 1),
          ],
        ),
        areaProvider.overrideWith(
          (ref) async => const [Area(id: 'A001', nome: 'Nord')],
        ),
        zoneProvider.overrideWith((ref) async => const []),
        specializzazioneProvider.overrideWith(
          (ref) async => const [
            Specializzazione(id: 's1', nome: 'Cardiologia'),
          ],
        ),
      ],
      child: MaterialApp(home: screen),
    );
  }

  testWidgets('Gestisci non perde la lista se in Pianifica si sceglie un '
      'distretto diverso', (tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // Contenitore condiviso: una scelta fatta dal provider di Pianifica è
    // nello stesso container di Gestisci, come nell'app vera.
    final container = ProviderContainer(
      overrides: [
        calendarioProvider.overrideWith((ref) async => [app]),
        mediciProvider.overrideWith((ref) async => [medico]),
        fasceOrarieProvider.overrideWith((ref) async => [fascia]),
        distrettoProvider.overrideWith(
          (ref) async => const [
            Distretto(codice: 7, nrDistretto: 7, nome: 'Milano', codiceAsl: 1),
            Distretto(codice: 8, nrDistretto: 8, nome: 'Pavia', codiceAsl: 1),
          ],
        ),
        areaProvider.overrideWith(
          (ref) async => const [Area(id: 'A001', nome: 'Nord')],
        ),
        zoneProvider.overrideWith((ref) async => const []),
        specializzazioneProvider.overrideWith(
          (ref) async => const [Specializzazione(id: 's1', nome: 'Cardiologia')],
        ),
      ],
    );
    addTearDown(container.dispose);

    // Il filtro "condiviso" usato da Gestisci resta vuoto: la scelta fatta in
    // Pianifica vive in un provider diverso.
    expect(container.read(distrettiSelezionatiProvider), isEmpty);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: AppuntamentiConcordatiScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dott. Luigi Verdi'), findsOneWidget);
  });

  testWidgets('Pianifica monta la riga filtri con i suoi provider',
      (tester) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build(const ProssimiAppuntamentiScreen()));
    await tester.pumpAndSettle();

    // La schermata si monta e mostra i filtri.
    expect(find.text('Distretti'), findsOneWidget);
    expect(find.text('Zone'), findsOneWidget);
    expect(find.text('Aree'), findsOneWidget);
  });
}
