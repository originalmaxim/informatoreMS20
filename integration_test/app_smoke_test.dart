import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:informatoreMS20/core/auth/password_giornaliera.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/main.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';
import 'package:informatoreMS20/presentation/screens/home_screen.dart';
import 'package:informatoreMS20/presentation/screens/prossimi_appuntamenti_screen.dart';

/// Smoke test end-to-end sul dispositivo reale, con il backend vero.
///
/// Esegue: avvio → inizializzazione Supabase → password del giorno → login
/// anonimo → HomeScreen, poi apre "Pianifica" (che esegue lo scheduler) e
/// verifica che non compaia un errore. Non scrive dati.
///
///   flutter test integration_test\app_smoke_test.dart -d windows \
///     --dart-define-from-file=env.json
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> attendi(WidgetTester tester, bool Function() condizione,
      {int tentativi = 120}) async {
    for (var i = 0; i < tentativi; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      if (condizione()) return;
    }
  }

  testWidgets('avvio, login anonimo, HomeScreen e Pianifica', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const MyApp()),
    );

    // Attende l'inizializzazione Supabase (o l'errore).
    await attendi(tester,
        () => find.byType(CircularProgressIndicator).evaluate().isEmpty);
    expect(find.textContaining('Errore inizializzazione Supabase'), findsNothing,
        reason: 'Supabase non si è inizializzato');

    // Schermata di login, oppure già autenticati (la sessione Supabase
    // persiste su disco: se esiste, l'app va dritta in HomeScreen).
    final haBottoneAccedi = find.text('Accedi').evaluate().isNotEmpty;
    debugPrint('login richiesto: $haBottoneAccedi');
    if (haBottoneAccedi) {
      // La password è calcolata dalla data di oggi: senza di essa il tap su
      // "Accedi" viene respinto e la HomeScreen non compare mai. Il campo
      // Password è l'ultimo: sopra c'è quello Utente.
      await tester.enterText(
        find.byType(TextField).last,
        passwordDelGiorno(DateTime.now()),
      );
      await tester.tap(find.text('Accedi'));
    }
    await attendi(
        tester, () => find.byType(HomeScreen).evaluate().isNotEmpty);
    expect(find.byType(HomeScreen), findsOneWidget);

    final connection = container.read(connectionStatusProvider);
    debugPrint('HOME OK — offline=${connection.offline} '
        'pending=${connection.pendingCount} failed=${connection.failedCount}');

    // Lascia arrivare i dati della dashboard.
    await attendi(tester, () => false, tentativi: 20);

    // Apre "Pianifica": esegue lo scheduler sui dati reali.
    await tester.tap(find.text('Pianifica').first);
    await attendi(tester,
        () => find.byType(ProssimiAppuntamentiScreen).evaluate().isNotEmpty);
    expect(find.byType(ProssimiAppuntamentiScreen), findsOneWidget);

    // Attende il caricamento (fasce + medici + generazione scheduler).
    await attendi(tester, () => false, tentativi: 60);

    final errori = find.textContaining('Errore');
    final erroreScheduler = find.textContaining('Scheduler');
    for (final e in errori.evaluate()) {
      debugPrint('  testo errore: ${(e.widget as Text).data}');
    }
    expect(erroreScheduler, findsNothing,
        reason: 'lo scheduler ha segnalato un errore sul dataset reale');
    expect(errori, findsNothing,
        reason: 'la schermata Pianifica mostra un errore');

    // Il calendario generato non deve essere vuoto.
    final medici = await container.read(mediciProvider.future);
    final fasce = await container.read(fasceOrarieProvider.future);
    final calendario = await container.read(calendarioProvider.future);
    final nrZero = fasce.where((f) => f.nr == 0).length;
    final conFasciaValida = calendario.where((a) => a.fasciaOrariaId != null)
        .length;

    debugPrint('DATI — medici=${medici.length} fasce=${fasce.length} '
        'fasce_nr0=$nrZero appuntamenti=${calendario.length} '
        'con_fascia=$conFasciaValida');

    expect(medici, isNotEmpty, reason: 'nessun medico letto da Supabase');
    expect(fasce, isNotEmpty, reason: 'nessuna fascia letta da Supabase');
    expect(nrZero, greaterThan(0),
        reason: 'nessuna fascia principale (nr=0): elenchi e prefill non funzionano');
    expect(calendario, isNotEmpty, reason: 'lo scheduler non ha generato nulla');
    expect(conFasciaValida, calendario.length,
        reason: 'ci sono appuntamenti senza fasciaOrariaId');

    // Ogni appuntamento deve puntare a una fascia del proprio medico.
    final fascePerId = {for (final f in fasce) f.id: f};
    var incoerenti = 0;
    for (final app in calendario) {
      final fascia = fascePerId[app.fasciaOrariaId];
      if (fascia == null || fascia.idMedico != app.medicoId) incoerenti++;
    }
    debugPrint('appuntamenti con fascia di un altro medico: $incoerenti');
    expect(incoerenti, 0);

    // `fasciaNumero` deve essere `nr` della fascia (0 = principale).
    // Vengono controllati solo i PROPOSTI, cioè quelli generati ora dallo
    // scheduler: quelli già in tabella sono dati storici creati prima della
    // correzione e non vanno riscritti da qui.
    var nrSbagliati = 0;
    var propostiConFascia = 0;
    for (final app in calendario) {
      if (app.stato != StatoCalendario.proposto) continue;
      if (app.fasciaOrariaId != null) propostiConFascia++;
      final fascia = fascePerId[app.fasciaOrariaId];
      if (fascia != null && app.fasciaNumero != fascia.nr) nrSbagliati++;
    }
    debugPrint('proposti con fascia: $propostiConFascia, '
        'con fasciaNumero != nr: $nrSbagliati');
    expect(propostiConFascia, greaterThan(0),
        reason: 'nessun appuntamento proposto generato');
    expect(nrSbagliati, 0,
        reason: 'lo scheduler scrive fasciaNumero diverso da nr');
  }, timeout: const Timeout(Duration(minutes: 4)));
}