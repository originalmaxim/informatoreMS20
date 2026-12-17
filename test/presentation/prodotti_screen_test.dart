import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/categoria_prodotto.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/prodotto.dart';
import 'package:informatoreMS20/core/models/variante_prodotto.dart';
import 'package:informatoreMS20/data/preferences/preferenze_store.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/prodotti_provider.dart';
import 'package:informatoreMS20/presentation/providers/utente_provider.dart';
import 'package:informatoreMS20/presentation/screens/prodotti_screen.dart';
import 'package:informatoreMS20/presentation/widgets/prodotto_dettaglio_dialog.dart';
import 'package:informatoreMS20/presentation/widgets/prodotto_foto.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// Regressione della schermata Prodotti: elenco diviso per categoria, foto e
/// nome affiancati, prezzo con listino barrato solo quando è diverso,
/// varianti, spunta per la futura email e scheda di dettaglio.
void main() {
  final idro = Prodotto(
    id: 1,
    sku: 'HIDRO-CONTROL-1',
    nome: 'Hidro-Control',
    descrizione:
        'Fotoprotezione specifica per pelli foto-danneggiate e fragili.\n\n'
        'Secondo paragrafo con i dettagli del trattamento.',
    idcateg: 1,
    prezzo: 18.9,
    listini: 22.0,
    disponibile: true,
    url: 'https://aquavis.it/prodotto/hidro-control/',
    urlfoto: 'https://example.invalid/hidro.jpg',
    varianti: const [
      VarianteProdotto(
        attributo: 'Formula',
        valore: 'Hidro-Control - Senza sali',
      ),
      VarianteProdotto(
        attributo: 'Formula',
        valore: 'Hidro-Control Plus - Con sali',
      ),
    ],
  );

  final sun = Prodotto(
    id: 2,
    sku: 'AK-SUN-REPAIR',
    nome: 'Sun Repair',
    idcateg: 2,
    prezzo: 29.9,
    listini: 29.9,
    disponibile: true,
  );

  final catalogo = [
    CategoriaProdotto(
      id: 1,
      descrizione: 'Dermatite Atopica',
      prodotti: [idro],
    ),
    CategoriaProdotto(
      id: 2,
      descrizione: 'Cura della pelle',
      prodotti: [sun],
    ),
  ];

  Widget build(
    List<CategoriaProdotto> categorie, {
    String utente = utenteProdotti,
    List<Medico> medici = const <Medico>[],
  }) {
    final utenteNotifier = UtenteCorrenteNotifier(PreferenzeMemoria())
      ..imposta(utente);
    return ProviderScope(
      overrides: [
        utenteCorrenteProvider.overrideWith((ref) => utenteNotifier),
        mediciProvider.overrideWith((ref) async => medici),
        catalogoProvider.overrideWith((ref) async => categorie),
      ],
      child: const MaterialApp(home: ProdottiScreen()),
    );
  }

  void schermoTelefono(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('elenco diviso per categoria con prezzo e varianti',
      (tester) async {
    schermoTelefono(tester);
    await tester.pumpWidget(build(catalogo));
    await tester.pumpAndSettle();

    expect(find.text('Dermatite Atopica'), findsOneWidget);
    expect(find.text('Cura della pelle'), findsOneWidget);
    expect(find.text('Hidro-Control'), findsOneWidget);
    expect(find.text('Sun Repair'), findsOneWidget);

    // Prezzo praticato; il listino barrato compare solo per Hidro-Control.
    expect(find.text('18,90 €'), findsOneWidget);
    expect(find.text('22,00 €'), findsOneWidget);
    final listino = tester.widget<Text>(find.text('22,00 €'));
    expect(listino.style?.decoration, TextDecoration.lineThrough);

    // Per Sun Repair prezzo e listino coincidono: una sola cifra, non barrata.
    expect(find.text('29,90 €'), findsOneWidget);

    // Le varianti possibili stanno nella riga.
    expect(
      find.text('Formula: Hidro-Control - Senza sali · '
          'Hidro-Control Plus - Con sali'),
      findsOneWidget,
    );
  });

  testWidgets('la spunta aggiorna il conteggio degli articoli selezionati',
      (tester) async {
    schermoTelefono(tester);
    await tester.pumpWidget(build(catalogo));
    await tester.pumpAndSettle();

    expect(find.text('1 articolo selezionato'), findsNothing);

    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();

    expect(find.text('1 articolo selezionato'), findsOneWidget);

    await tester.tap(find.text('Deseleziona'));
    await tester.pumpAndSettle();

    expect(find.text('1 articolo selezionato'), findsNothing);
  });

  testWidgets(
      'il tasto email chiede il medico e propone la sua email, poi avvisa '
      'che manca la configurazione', (tester) async {
    schermoTelefono(tester);
    final medico = Medico(
      id: 'm1',
      nome: 'Dott.ssa Rossi',
      specializzazioneId: 's1',
      periodicitaGiorni: 30,
      email: 'rossi@example.it',
    );

    await tester.pumpWidget(build(catalogo, medici: [medico]));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Invia gli articoli selezionati'));
    await tester.pumpAndSettle();

    expect(find.text('Invio email'), findsOneWidget);
    expect(find.text('Nessun articolo selezionato.'), findsOneWidget);

    // Senza scegliere il medico non c'è nessuna email: il campo è vuoto.
    var campo = tester.widget<TextField>(find.byType(TextField));
    expect(campo.controller?.text, isEmpty);

    // Scegliendo il medico con email in anagrafica, l'email viene proposta.
    await tester.tap(find.text('Nessun medico (email manuale)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dott.ssa Rossi').last);
    await tester.pumpAndSettle();

    campo = tester.widget<TextField>(find.byType(TextField));
    expect(campo.controller?.text, 'rossi@example.it');
    expect(
      find.text('Email presa dall\'anagrafica del medico: puoi modificarla.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Invia'));
    await tester.pumpAndSettle();

    expect(find.text('Manca configurazione posta.'), findsOneWidget);
    expect(find.text('Invio email'), findsNothing);
  });

  testWidgets('email scritta a mano senza scegliere un medico',
      (tester) async {
    schermoTelefono(tester);
    await tester.pumpWidget(build(catalogo));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Invia gli articoli selezionati'));
    await tester.pumpAndSettle();

    // Senza email il tasto Invia non chiude: chiede il destinatario.
    await tester.tap(find.text('Invia'));
    await tester.pumpAndSettle();
    expect(find.text('Inserisci l\'email del destinatario.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'destinatario@example.it');
    await tester.tap(find.text('Invia'));
    await tester.pumpAndSettle();

    expect(find.text('Manca configurazione posta.'), findsOneWidget);
  });

  testWidgets('toccando la riga si apre la scheda con la descrizione',
      (tester) async {
    schermoTelefono(tester);
    await tester.pumpWidget(build(catalogo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Hidro-Control'));
    await tester.pumpAndSettle();

    expect(find.text('Descrizione'), findsOneWidget);
    expect(
      find.textContaining('Fotoprotezione specifica per pelli'),
      findsOneWidget,
    );
    expect(find.text('Cod. HIDRO-CONTROL-1'), findsOneWidget);
    // La scheda si chiude senza toccare la spunta.
    await tester.tap(find.text('Chiudi').last);
    await tester.pumpAndSettle();
    expect(find.text('Descrizione'), findsNothing);
  });

  testWidgets('toccando la foto si apre a schermo intero con zoom',
      (tester) async {
    schermoTelefono(tester);
    await tester.pumpWidget(build(catalogo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Hidro-Control'));
    await tester.pumpAndSettle();

    // La foto della scheda (l'ultima: la prima è nella riga della lista)
    // apre il visualizzatore a schermo intero.
    await tester.tap(find.byType(ProdottoFoto).last);
    await tester.pumpAndSettle();

    final visore = find.byType(InteractiveViewer);
    expect(visore, findsOneWidget);
    expect(tester.widget<InteractiveViewer>(visore).maxScale, 5);

    // La X chiude solo lo schermo intero: la scheda dettaglio resta sotto.
    await tester.tap(find.byTooltip('Chiudi foto'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(find.text('Descrizione'), findsOneWidget);

    await tester.tap(find.text('Chiudi').last);
    await tester.pumpAndSettle();
  });

  testWidgets('la scheda mostra il link del prodotto e lo apre nel browser',
      (tester) async {
    schermoTelefono(tester);
    final launcher = _UrlLauncherFake();
    final originale = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = originale);

    await tester.pumpWidget(build(catalogo));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hidro-Control'));
    await tester.pumpAndSettle();

    const pagina = 'https://aquavis.it/prodotto/hidro-control/';
    expect(find.text(pagina), findsOneWidget);

    await tester.tap(find.text(pagina));
    await tester.pumpAndSettle();
    expect(launcher.aperti, [pagina]);
  });

  test('uriProdotto accetta solo http/https e aggiunge lo schema', () {
    expect(uriProdotto('aquavis.it/x')?.toString(), 'https://aquavis.it/x');
    expect(
      uriProdotto(' https://aquavis.it/x ')?.toString(),
      'https://aquavis.it/x',
    );
    expect(uriProdotto('javascript:alert(1)'), isNull);
    expect(uriProdotto(''), isNull);
    expect(uriProdotto(null), isNull);
  });

  testWidgets('la riga resta compatta a 360px, senza overflow',
      (tester) async {
    schermoTelefono(tester);
    await tester.pumpWidget(build(catalogo));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'per adesso la scheda è attiva per tutti gli utenti '
      '(filtro per utente spento)', (tester) async {
    schermoTelefono(tester);
    // Un utente qualsiasi, non `maxim`: con `_prodottiSoloPerMaxim` a false
    // la scheda deve mostrare il catalogo, non l'avviso.
    await tester.pumpWidget(
      build(catalogo, utente: 'franco.savarese@libero.it'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Non attiva per questo utente.'), findsNothing);
    expect(find.text('Hidro-Control'), findsOneWidget);
    expect(find.byType(Checkbox), findsWidgets);
    expect(find.byTooltip('Invia gli articoli selezionati'), findsOneWidget);
  });
}

/// Sostituisce il launcher vero: registra gli URL e non apre nulla.
class _UrlLauncherFake extends UrlLauncherPlatform {
  final List<String> aperti = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    aperti.add(url);
    return true;
  }
}
