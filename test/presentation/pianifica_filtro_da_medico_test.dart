import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/filtri_pianifica_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/screens/prossimi_appuntamenti_screen.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_riga.dart';

/// Regressione: in Pianifica ogni riga ha un pulsante che apre "Filtra solo
/// quelli :" con distretto, area e zona del medico toccato. Confermando, i
/// tre filtri di Pianifica vengono impostati — gli stessi provider dei combo
/// in alto — così lo scheduler rigenera solo tra quei medici.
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
    distrettoId: 7,
    zonaId: 'z1',
    idArea: 'A001',
    indirizzo: 'Via Marconi 1',
  );

  final appuntamento = CalendarioAppuntamento(
    id: 'a1',
    medicoId: 'm1',
    data: DateTime.now().add(const Duration(days: 2)),
    stato: StatoCalendario.concordato,
    fasciaOrariaId: 'f1',
  );

  ProviderContainer container() {
    return ProviderContainer(overrides: [
      calendarioProvider.overrideWith((ref) async => [appuntamento]),
      mediciProvider.overrideWith((ref) async => [medico]),
      fasceOrarieProvider.overrideWith((ref) async => [fascia]),
      specializzazioneProvider.overrideWith(
        (ref) async => const [
          Specializzazione(id: 's1', nome: 'Cardio', icona: Icons.favorite),
        ],
      ),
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
      zoneProvider.overrideWith(
        (ref) async => const [
          Zona(id: 'z1', nome: 'Zona Nord', coloreHex: '#FF0000'),
        ],
      ),
      areaProvider.overrideWith(
        (ref) async => const [Area(id: 'A001', nome: 'Area Uno')],
      ),
    ]);
  }

  testWidgets('il pulsante apre il popup, senza filtri attivi le spunte '
      'partono vuote e "Filtra" imposta solo i criteri spuntati',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = container();
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: ProssimiAppuntamentiScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(AppuntamentoRigaCompatta), findsOneWidget);
    // Il pulsante sta nella card.
    final pulsante = find.descendant(
      of: find.byType(AppuntamentoRigaCompatta),
      matching: find.byIcon(Icons.filter_alt_outlined),
    );
    expect(pulsante, findsOneWidget);

    await tester.tap(pulsante);
    await tester.pumpAndSettle();

    expect(find.text('Filtra solo quelli :'), findsOneWidget);
    expect(find.text('7 - Milano Centro'), findsOneWidget);

    // Le spunte partono tutte scoperte.
    for (final tile in tester.widgetList<CheckboxListTile>(
      find.byType(CheckboxListTile),
    )) {
      expect(tile.value, isFalse,
          reason: 'le scelte sono proposte scoperte, non già attive');
    }

    // Spunta solo "Distretto" e conferma.
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Distretto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filtra'));
    await tester.pumpAndSettle();

    expect(c.read(distrettiPianificaProvider), {7});
    expect(c.read(zonePianificaProvider), isEmpty);
    expect(c.read(areePianificaProvider), isEmpty);
  });

  testWidgets('riaprendo il popup le spunte riflettono i filtri già attivi',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = container();
    addTearDown(c.dispose);

    // Un filtro già attivo, come dopo un "Filtra" precedente.
    c.read(distrettiPianificaProvider.notifier).replaceAll({7});
    c.read(areePianificaProvider.notifier).replaceAll({'A001'});

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: ProssimiAppuntamentiScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.filter_alt_outlined));
    await tester.pumpAndSettle();

    final spunte = {
      for (final tile in tester.widgetList<CheckboxListTile>(
        find.byType(CheckboxListTile),
      ))
        (tile.title as Text).data: tile.value,
    };
    expect(spunte['Distretto'], isTrue);
    expect(spunte['Area'], isTrue);
    expect(spunte['Zona'], isFalse,
        reason: 'zona non era filtrata: deve restare scoperta');
  });

  testWidgets('"Indietro" non tocca i filtri', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = container();
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: ProssimiAppuntamentiScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.filter_alt_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Indietro'));
    await tester.pumpAndSettle();

    expect(c.read(distrettiPianificaProvider), isEmpty);
    expect(c.read(zonePianificaProvider), isEmpty);
    expect(c.read(areePianificaProvider), isEmpty);
  });

  testWidgets('"Spunta tutto" seleziona i tre criteri e "Filtra" li applica',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = container();
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: ProssimiAppuntamentiScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.filter_alt_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Spunta tutto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Filtra'));
    await tester.pumpAndSettle();

    expect(c.read(distrettiPianificaProvider), {7});
    expect(c.read(areePianificaProvider), {'A001'});
    expect(c.read(zonePianificaProvider), {'z1'});
  });

  testWidgets('il pulsante storico dentro la finestra filtri apre le visite '
      'del medico e il popup resta sotto', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = container();
    addTearDown(c.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: ProssimiAppuntamentiScreen()),
    ));
    await tester.pumpAndSettle();

    // Il pulsante storico non è più sulla riga: sta nella finestra "Filtra
    // solo quelli :".
    expect(find.byIcon(Icons.history_rounded), findsNothing);
    await tester.tap(find.byIcon(Icons.filter_alt_outlined));
    await tester.pumpAndSettle();

    // Accanto a "Spunta tutto", con la sua etichetta.
    expect(find.text('Storico'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.history_rounded));
    await tester.pumpAndSettle();

    expect(find.text('AQUAVIS - Storico visite'), findsOneWidget);

    // Tornando indietro il popup dei filtri è ancora aperto.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Filtra solo quelli :'), findsOneWidget);
  });

  testWidgets('"Togli filtri" svuota i tre filtri e torna alla lista completa',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final c = container();
    addTearDown(c.dispose);

    // Si parte con un filtro già attivo, come se l'utente avesse usato i
    // combo in alto.
    c.read(distrettiPianificaProvider.notifier).replaceAll({7});
    c.read(zonePianificaProvider.notifier).replaceAll({'z1'});
    c.read(areePianificaProvider.notifier).replaceAll({'A001'});

    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: ProssimiAppuntamentiScreen()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.filter_alt_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Togli filtri'));
    await tester.pumpAndSettle();

    expect(c.read(distrettiPianificaProvider), isEmpty);
    expect(c.read(zonePianificaProvider), isEmpty);
    expect(c.read(areePianificaProvider), isEmpty);
  });
}
