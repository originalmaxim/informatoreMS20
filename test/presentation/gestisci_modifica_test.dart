import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/screens/appuntamenti_concordati_screen.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_riga.dart';

/// Regressione: toccare un appuntamento in "Gestisci" apre la finestra di
/// dettaglio condivisa (quella di Pianifica e del "Nuovo appuntamento"), non
/// più la vecchia schermata "Modifica Appuntamento".
///
/// La distinzione conta perché la finestra mostra dati del medico e della
/// fascia che la vecchia schermata non aveva, e mantiene le azioni di stato
/// ("Annulla appuntamento", "Effettuato") già presenti in Pianifica.
void main() {
  final domani = DateTime.now().dateOnly.add(const Duration(days: 1));

  final medico = Medico(
    id: 'm1',
    nome: 'Dott. Luigi Verdi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
    telefono: '333 1234567',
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

  final app = CalendarioAppuntamento(
    id: 'a1',
    medicoId: 'm1',
    data: DateTime(domani.year, domani.month, domani.day, 9, 0),
    stato: StatoCalendario.concordato,
    fasciaOrariaId: 'f1',
  );

  Widget build(List<CalendarioAppuntamento> salvati) {
    return ProviderScope(
      overrides: [
        calendarioProvider.overrideWith((ref) async => [app]),
        mediciProvider.overrideWith((ref) async => [medico]),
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
        specializzazioneProvider.overrideWith(
          (ref) async => const [Specializzazione(id: 's1', nome: 'Cardiologia')],
        ),
        salvaAppuntamentoProvider.overrideWith(
          (ref) => (CalendarioAppuntamento a) async {
            salvati.add(a);
            return const WriteResult(mutationId: 'mut-1', synced: true);
          },
        ),
      ],
      child: const MaterialApp(home: AppuntamentiConcordatiScreen()),
    );
  }

  Future<void> apriAppuntamento(
    WidgetTester tester,
    List<CalendarioAppuntamento> salvati,
  ) async {
    tester.view.physicalSize = const Size(500, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build(salvati));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(AppuntamentoRigaCompatta));
    await tester.pumpAndSettle();
  }

  testWidgets('toccare un appuntamento apre la finestra di dettaglio',
      (tester) async {
    await apriAppuntamento(tester, []);

    // È la finestra condivisa, non una schermata con AppBar.
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Modifica Appuntamento'), findsNothing);

    // Mostra quello che la vecchia schermata non aveva. Scoped al dialog: la
    // stessa riga compatta sotto porta già l'indirizzo.
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Via Roma 12, Milano'),
      ),
      findsOneWidget,
    );
    expect(find.text('Poliambulatorio San Carlo'), findsOneWidget);
    expect(find.text('333 1234567'), findsWidgets);

    // Le azioni di stato restano: in Gestisci l'appuntamento è in tabella.
    expect(find.text('Annulla appuntamento'), findsOneWidget);
    expect(find.text('Effettuato'), findsOneWidget);
  });

  testWidgets('Conferma salva senza cambiare lo stato', (tester) async {
    final salvati = <CalendarioAppuntamento>[];
    await apriAppuntamento(tester, salvati);

    await tester.tap(find.text('Conferma'));
    await tester.pumpAndSettle();

    expect(salvati, hasLength(1));
    expect(salvati.single.stato, StatoCalendario.concordato);
    expect(salvati.single.id, 'a1');
  });
}
