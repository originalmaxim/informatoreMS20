import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/screens/prossimi_appuntamenti_screen.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_dettaglio_dialog.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_riga.dart';

/// Finestra di dettaglio aperta da Pianifica toccando un appuntamento.
///
/// Sostituisce i due popup precedenti: quella per la conferma (solo i proposti)
/// e il bottom sheet con tre voci (gli altri stati). La finestra è una sola e
/// mostra tutti i dati della fascia e del medico, con data e ora modificabili;
/// cambiano i tasti, in base allo stato.
void main() {
  final domani = DateTime.now().dateOnly.add(const Duration(days: 1));

  final medico = Medico(
    id: 'm1',
    nome: 'Dott. Luigi Verdi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
    telefono: '333 1234567',
    annotazioni: 'Chiedere campioni omaggio',
    prodotti: 'Integratore Alfa',
  );

  final fascia = FasciaOraria(
    id: 'f1',
    idMedico: 'm1',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 7,
    zonaId: 'z1',
    struttura: 'Poliambulatorio San Carlo',
    indirizzo: 'Via Roma 12, Milano',
  );

  const distretto = Distretto(
    codice: 7,
    nrDistretto: 7,
    nome: 'Milano Centro',
    codiceAsl: 1,
  );

  const zona = Zona(id: 'z1', nome: 'Zona Nord', coloreHex: '#006A65');

  const specializzazione = Specializzazione(id: 's1', nome: 'Cardiologia');

  CalendarioAppuntamento app(
    StatoCalendario stato, {
    String? annotazioni,
  }) => CalendarioAppuntamento(
    id: 'a1',
    medicoId: 'm1',
    data: DateTime(domani.year, domani.month, domani.day, 9, 0),
    stato: stato,
    fasciaOrariaId: 'f1',
    annotazioni: annotazioni,
  );

  Widget build(
    CalendarioAppuntamento appuntamento,
    List<CalendarioAppuntamento> salvati,
  ) {
    return ProviderScope(
      overrides: [
        calendarioProvider.overrideWith((ref) async => [appuntamento]),
        mediciProvider.overrideWith((ref) async => [medico]),
        fasceOrarieProvider.overrideWith((ref) async => [fascia]),
        distrettoProvider.overrideWith((ref) async => const [distretto]),
        zoneProvider.overrideWith((ref) async => const [zona]),
        specializzazioneProvider.overrideWith(
          (ref) async => const [specializzazione],
        ),
        salvaAppuntamentoProvider.overrideWith(
          (ref) => (CalendarioAppuntamento a) async {
            salvati.add(a);
            return const WriteResult(mutationId: 'mut-1', synced: true);
          },
        ),
      ],
      child: const MaterialApp(home: ProssimiAppuntamentiScreen()),
    );
  }

  Future<List<CalendarioAppuntamento>> apriDialog(
    WidgetTester tester,
    StatoCalendario stato, {
    String? annotazioni,
  }) async {
    tester.view.physicalSize = const Size(500, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final salvati = <CalendarioAppuntamento>[];
    await tester.pumpWidget(
      build(app(stato, annotazioni: annotazioni), salvati),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(AppuntamentoRigaCompatta));
    await tester.pumpAndSettle();
    return salvati;
  }

  testWidgets('la proposta mostra tutti i dati della fascia e del medico',
      (tester) async {
    await apriDialog(tester, StatoCalendario.proposto);

    expect(tester.takeException(), isNull);

    // Anagrafica del medico. Il telefono compare anche nella card in lista,
    // sotto la finestra: sono due occorrenze, ed è voluto.
    expect(find.text('Dott. Luigi Verdi'), findsWidgets);
    expect(find.text('Cardiologia'), findsOneWidget);
    expect(find.text('333 1234567'), findsNWidgets(2));
    expect(find.text('Chiedere campioni omaggio'), findsOneWidget);
    expect(find.text('Integratore Alfa'), findsOneWidget);

    // Fascia e luogo.
    expect(find.text('09:00 – 12:00'), findsOneWidget);
    expect(find.text('Poliambulatorio San Carlo'), findsOneWidget);
    expect(find.text('Via Roma 12, Milano'), findsOneWidget);
    expect(find.text('Zona Nord'), findsOneWidget);
    expect(find.text('7 - Milano Centro'), findsOneWidget);

    // Data e ora modificabili, già valorizzate. L'ora compare anche nel blocco
    // orario della card, sotto la finestra: qui interessa quella del campo.
    expect(find.text(domani.formatItalia()), findsOneWidget);
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('09:00')),
      findsOneWidget,
    );

    // Proposto: solo i due tasti, niente "Effettuato" né "Annulla".
    expect(find.text('Conferma'), findsOneWidget);
    expect(find.text('Indietro'), findsOneWidget);
    expect(find.text('Effettuato'), findsNothing);
    expect(find.text('Annulla appuntamento'), findsNothing);
  });

  testWidgets('confermare una proposta la salva come confermata',
      (tester) async {
    final salvati = await apriDialog(tester, StatoCalendario.proposto);

    await tester.tap(find.text('Conferma'));
    await tester.pumpAndSettle();

    expect(salvati, hasLength(1));
    expect(salvati.single.stato, StatoCalendario.confermato);
    // La data non è stata toccata: resta quella della proposta.
    expect(salvati.single.data, app(StatoCalendario.proposto).data);
    expect(find.text('Appuntamento confermato'), findsOneWidget);
  });

  testWidgets('un appuntamento già in calendario mostra tutti e quattro i tasti',
      (tester) async {
    await apriDialog(tester, StatoCalendario.concordato);

    expect(tester.takeException(), isNull);

    // Stessi dati della proposta (telefono anche nella card sottostante).
    expect(find.text('333 1234567'), findsNWidgets(2));
    expect(find.text('Via Roma 12, Milano'), findsOneWidget);
    expect(find.text('Zona Nord'), findsOneWidget);
    expect(find.text('7 - Milano Centro'), findsOneWidget);

    expect(find.text('Indietro'), findsOneWidget);
    expect(find.text('Annulla appuntamento'), findsOneWidget);
    expect(find.text('Effettuato'), findsOneWidget);
    expect(find.text('Conferma'), findsOneWidget);
  });

  testWidgets('"Effettuato" chiede se prefissare, e "Solo effettuato" salva '
      'solo lo stato fatto', (tester) async {
    final salvati = await apriDialog(tester, StatoCalendario.concordato);

    await tester.tap(find.text('Effettuato'));
    await tester.pumpAndSettle();

    // Prima la domanda: non deve aver scritto nulla.
    expect(find.text('Appuntamento effettuato'), findsOneWidget);
    expect(salvati, isEmpty);

    await tester.tap(find.text('Solo effettuato'));
    await tester.pumpAndSettle();

    expect(salvati, hasLength(1));
    expect(salvati.single.stato, StatoCalendario.fatto);
    expect(find.text('Appuntamento segnato come effettuato'), findsOneWidget);
  });

  testWidgets('"Effettuato" + "Prefissa nuova visita" apre la scheda col '
      'vecchio medico e la data vuota', (tester) async {
    final salvati = await apriDialog(tester, StatoCalendario.concordato);

    await tester.tap(find.text('Effettuato'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prefissa nuova visita'));
    await tester.pumpAndSettle();

    // La seconda scheda è aperta, con i dati del vecchio appuntamento e la
    // data da scegliere: niente deve essere stato scritto finora.
    expect(salvati, isEmpty);
    expect(find.text('Dott. Luigi Verdi'), findsWidgets);
    expect(find.text('Via Roma 12, Milano'), findsOneWidget);
    expect(find.text('Seleziona data'), findsOneWidget);
    expect(find.text('Da scegliere'), findsOneWidget);
    // La vecchia data non è più nell'appuntamento: il gruppo della lista
    // sottostante la mostra ancora, ma la scheda no.
    expect(find.text('Annulla appuntamento'), findsNothing);
    expect(find.text('Effettuato'), findsNothing);
    expect(find.text('Conferma'), findsOneWidget);
  });

  testWidgets('la scheda nuova non si conferma senza data', (tester) async {
    final salvati = await apriDialog(tester, StatoCalendario.concordato);

    await tester.tap(find.text('Effettuato'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prefissa nuova visita'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Conferma'));
    await tester.pumpAndSettle();

    expect(salvati, isEmpty, reason: 'senza data non si scrive nulla');
    expect(find.text('Seleziona la data'), findsOneWidget);
  });

  testWidgets('confermata la scheda nuova, il vecchio diventa fatto e il '
      'nuovo è concordato', (tester) async {
    final oggi = DateTime.now().dateOnly;
    // Una data diversa da quella dell'appuntamento (domani), scelta col tap
    // sul calendario. +20 giorni può cadere nel mese successivo: in quel caso
    // il picker si sposta avanti una volta prima di toccare il giorno.
    final dataScelta = oggi.add(const Duration(days: 20));
    final salvati = await apriDialog(tester, StatoCalendario.concordato);

    await tester.tap(find.text('Effettuato'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prefissa nuova visita'));
    await tester.pumpAndSettle();

    // La data va scelta con il tap sul giorno del calendario: il campo di
    // testo del picker non è digitabile nella build di test.
    await tester.tap(find.text('Seleziona data'));
    await tester.pumpAndSettle();
    if (dataScelta.month != oggi.month || dataScelta.year != oggi.year) {
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
    }
    final giornoScelto = dataScelta.day.toString();
    await tester.tap(find.text(giornoScelto).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Conferma'));
    await tester.pumpAndSettle();

    expect(salvati, hasLength(2),
        reason: 'una scrittura per il nuovo appuntamento e una per il vecchio');
    final nuovo = salvati.firstWhere((a) => a.id != 'a1');
    final vecchio = salvati.firstWhere((a) => a.id == 'a1');
    expect(nuovo.stato, StatoCalendario.concordato);
    expect(nuovo.medicoId, 'm1');
    expect(nuovo.fasciaOrariaId, 'f1');
    expect(nuovo.soloData, dataScelta);
    // Il vecchio cambia stato SOLO alla fine: era ancora concordato fino a
    // qui.
    expect(vecchio.stato, StatoCalendario.fatto);
  });

  testWidgets('"Annulla appuntamento" chiede se archiviare o spostare',
      (tester) async {
    final salvati = await apriDialog(tester, StatoCalendario.confermato);

    await tester.tap(find.text('Annulla appuntamento'));
    await tester.pumpAndSettle();

    // La domanda: ancora niente scritto.
    expect(find.text('Salva come annullato'), findsOneWidget);
    expect(find.text('Sposta a nuova data'), findsOneWidget);
    expect(salvati, isEmpty);

    await tester.tap(find.text('Salva come annullato'));
    await tester.pumpAndSettle();

    expect(salvati, hasLength(1));
    expect(salvati.single.stato, StatoCalendario.annullato);
  });

  testWidgets('"Annulla appuntamento" + "Sposta" apre la scheda con la data '
      'attuale da cambiare', (tester) async {
    final salvati = await apriDialog(tester, StatoCalendario.confermato);

    await tester.tap(find.text('Annulla appuntamento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sposta a nuova data'));
    await tester.pumpAndSettle();

    // Scheda nuova con i dati del vecchio: data già compilata su quella
    // attuale (è l'appuntamento da spostare), non vuota.
    expect(salvati, isEmpty);
    expect(find.text(domani.formatItalia()), findsOneWidget);
    expect(find.text('Seleziona data'), findsNothing);
    expect(find.text('Conferma'), findsOneWidget);
  });

  testWidgets('chiudere la scheda nuova non tocca il vecchio appuntamento',
      (tester) async {
    final salvati = await apriDialog(tester, StatoCalendario.confermato);

    await tester.tap(find.text('Annulla appuntamento'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sposta a nuova data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Indietro'));
    await tester.pumpAndSettle();

    // Nessuna scrittura: il vecchio resta com'era.
    expect(salvati, isEmpty);
    expect(find.byType(AppuntamentoRigaCompatta), findsOneWidget);
  });

  testWidgets('"Indietro" chiude la finestra senza scrivere nulla',
      (tester) async {
    final salvati = await apriDialog(tester, StatoCalendario.concordato);

    await tester.tap(find.text('Indietro'));
    await tester.pumpAndSettle();

    expect(salvati, isEmpty);
    expect(find.text('7 - Milano Centro'), findsNothing,
        reason: 'la finestra è chiusa');
    // La lista è ancora lì.
    expect(find.byType(AppuntamentoRigaCompatta), findsOneWidget);
  });

  testWidgets('le annotazioni dell\'appuntamento salvate vengono mostrate',
      (tester) async {
    await apriDialog(
      tester,
      StatoCalendario.concordato,
      annotazioni: 'Portare referto della scorsa visita',
    );

    expect(find.text('Portare referto della scorsa visita'), findsOneWidget);
    // È il campo dell'appuntamento, non quello dell'anagrafica medico: le due
    // annotazioni devono restare distinte.
    expect(find.text('Annotazioni appuntamento'), findsOneWidget);
    expect(find.text('Annotazioni medico'), findsOneWidget);
    expect(find.text('Chiedere campioni omaggio'), findsOneWidget);
  });

  testWidgets('la nota scritta nel campo viene salvata con l\'appuntamento',
      (tester) async {
    final salvati = await apriDialog(tester, StatoCalendario.proposto);

    await tester.enterText(
      find.byType(TextField),
      'Telefonare prima di uscire',
    );
    await tester.pump();

    await tester.tap(find.text('Conferma'));
    await tester.pumpAndSettle();

    expect(salvati, hasLength(1));
    expect(salvati.single.annotazioni, 'Telefonare prima di uscire');
    expect(salvati.single.stato, StatoCalendario.confermato);
  });

  testWidgets('svuotare il campo salva null, non una stringa vuota',
      (tester) async {
    final salvati = await apriDialog(
      tester,
      StatoCalendario.concordato,
      annotazioni: 'Nota vecchia',
    );

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();

    await tester.tap(find.text('Conferma'));
    await tester.pumpAndSettle();

    expect(salvati.single.annotazioni, isNull,
        reason: 'gli spazi non devono diventare una nota');
  });

  testWidgets('un appuntamento fatto è storia: solo "Indietro" e nessun '
      'campo modificabile', (tester) async {
    tester.view.physicalSize = const Size(500, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fatto = app(
      StatoCalendario.fatto,
      annotazioni: 'Portare referto della scorsa visita',
    );

    // Lo Storico non c'entra: la sola lettura vale anche in una schermata
    // "normale" (qui nessun `statico: true`).
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mediciProvider.overrideWith((ref) async => [medico]),
          fasceOrarieProvider.overrideWith((ref) async => [fascia]),
          distrettoProvider.overrideWith((ref) async => const [distretto]),
          zoneProvider.overrideWith((ref) async => const [zona]),
          specializzazioneProvider.overrideWith(
            (ref) async => const [specializzazione],
          ),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    await mostraAppuntamentoDettaglio(
                      context,
                      ref,
                      app: fatto,
                      medico: medico,
                    );
                  },
                  child: const Text('apri'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('apri'));
    await tester.pumpAndSettle();

    // Nessun tasto che scriva o cambi stato: solo "Indietro" (la X in alto ha
    // lo stesso significato).
    expect(find.text('Indietro'), findsOneWidget);
    expect(find.text('Conferma'), findsNothing);
    expect(find.text('Effettuato'), findsNothing);
    expect(find.text('Annulla appuntamento'), findsNothing);

    // Data, ora e annotazioni non sono campi ma testo: non si modificano.
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Portare referto della scorsa visita'), findsOneWidget);

    // "Indietro" chiude e basta.
    await tester.tap(find.text('Indietro'));
    await tester.pumpAndSettle();
    expect(find.text('Portare referto della scorsa visita'), findsNothing);
    expect(find.text('apri'), findsOneWidget);
  });
}
