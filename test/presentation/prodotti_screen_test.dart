import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/categoria_prodotto.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/prodotto.dart';
import 'package:informatoreMS20/core/models/variante_prodotto.dart';
import 'package:informatoreMS20/data/preferences/preferenze_store.dart';
import 'package:informatoreMS20/data/repositories/catalogo_repository.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/prodotti_provider.dart';
import 'package:informatoreMS20/presentation/providers/utente_provider.dart';
import 'package:informatoreMS20/presentation/screens/prodotti_screen.dart';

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
    CatalogoRepository? repository,
    List<Medico> medici = const <Medico>[],
  }) {
    final utenteNotifier = UtenteCorrenteNotifier(PreferenzeMemoria())
      ..imposta(utente);
    return ProviderScope(
      overrides: [
        utenteCorrenteProvider.overrideWith((ref) => utenteNotifier),
        mediciProvider.overrideWith((ref) async => medici),
        if (repository != null)
          catalogoRepositoryProvider.overrideWith((ref) => repository)
        else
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

  testWidgets('la riga resta compatta a 360px, senza overflow',
      (tester) async {
    schermoTelefono(tester);
    await tester.pumpWidget(build(catalogo));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('per gli altri utenti mostra solo l\'avviso e non legge il catalogo',
      (tester) async {
    schermoTelefono(tester);
    var letture = 0;

    await tester.pumpWidget(
      build(
        catalogo,
        utente: 'franco.savarese@libero.it',
        repository: _RepositoryContaLetture(() => letture++),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Non attiva per questo utente.'), findsOneWidget);
    expect(find.text('Dermatite Atopica'), findsNothing);
    expect(find.text('Hidro-Control'), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    expect(find.byTooltip('Invia gli articoli selezionati'), findsNothing);
    expect(
      letture,
      0,
      reason: 'per un utente non abilitato il catalogo non deve essere letto',
    );
  });

  testWidgets('l\'utente maxim è riconosciuto senza spazi e maiuscole',
      (tester) async {
    schermoTelefono(tester);
    await tester.pumpWidget(build(catalogo, utente: ' Maxim '));
    await tester.pumpAndSettle();

    expect(find.text('Hidro-Control'), findsOneWidget);
    expect(find.text('Non attiva per questo utente.'), findsNothing);
  });
}

class _RepositoryContaLetture implements CatalogoRepository {
  _RepositoryContaLetture(this._onLettura);

  final void Function() _onLettura;

  @override
  Future<List<CategoriaProdotto>> getCatalogo() async {
    _onLettura();
    return const <CategoriaProdotto>[];
  }
}
