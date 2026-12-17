import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/screens/appuntamenti_concordati_screen.dart';

/// Regressione di layout: la card di "Gestisci" è stata compattata (icona
/// specializzazione accanto al nome, indirizzo e zona su una sola riga).
/// Qui si verifica che con dati reali e un telefono lungo la card non trabocchi
/// e che l'altezza resti contenuta.
void main() {
  final medico = Medico(
    id: 'm1',
    nome: 'Dott.ssa Anna Maria Bianchi Rossi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
    telefono: '+39 02 1234567 interno 89',
  );

  final fascia = FasciaOraria(
    id: 'f1',
    idMedico: 'm1',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 7,
    zonaId: 'z1',
    struttura: 'Poliambulatorio Centrale',
    indirizzo: 'Via Guglielmo Marconi 128, Milano',
  );

  // Data relativa a oggi: Gestisci mostra solo gli appuntamenti da oggi in
  // avanti, quindi una data fissa scade e fa fallire il test il giorno dopo.
  final domani = DateTime.now().add(const Duration(days: 1));
  final app = CalendarioAppuntamento(
    id: 'a1',
    medicoId: 'm1',
    data: DateTime(domani.year, domani.month, domani.day, 9, 30),
    stato: StatoCalendario.concordato,
    fasciaOrariaId: 'f1',
  );

  Widget build() {
    return ProviderScope(
      overrides: [
        calendarioProvider.overrideWith((ref) async => [app]),
        mediciProvider.overrideWith((ref) async => [medico]),
        specializzazioneProvider.overrideWith(
          (ref) async => const [
            Specializzazione(
              id: 's1',
              nome: 'Cardiologia',
              icona: Icons.favorite,
            ),
          ],
        ),
        fasceOrarieProvider.overrideWith((ref) async => [fascia]),
        zoneProvider.overrideWith(
          (ref) async => const [
            Zona(id: 'z1', nome: 'Zona Nord', coloreHex: '#0066CC'),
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
      ],
      child: const MaterialApp(home: AppuntamentiConcordatiScreen()),
    );
  }

  testWidgets('la card compatta non trabocca e mostra indirizzo e zona',
      (tester) async {
    // Larghezza volutamente stretta: è il caso che fa traboccare una Row.
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull,
        reason: 'overflow nella card compatta');

    // Nome medico presente, senza la riga con il nome della specializzazione.
    expect(find.text('Dott.ssa Anna Maria Bianchi Rossi'), findsOneWidget);
    expect(find.text('Cardiologia'), findsNothing,
        reason: 'il nome della specializzazione non deve più occupare una riga');

    // Indirizzo e zona sulla STESSA riga, separati da " - " e senza etichette.
    expect(
      find.text('Via Guglielmo Marconi 128, Milano - Zona Nord'),
      findsOneWidget,
    );

    // La struttura è stata tolta dalla card: l'indirizzo identifica già il
    // luogo e la riga in più allungava ogni card.
    expect(find.text('Poliambulatorio Centrale'), findsNothing,
        reason: 'la struttura non deve più comparire nella card');

    expect(find.text('09:30'), findsOneWidget);
  });

  testWidgets('la card resta sotto i 90px di altezza', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(build());
    await tester.pumpAndSettle();

    // Con nome + indirizzo/zona + telefono su 3 righe la card misura
    // ~72px, contro i ~150px del layout originale (che spendeva una riga per
    // il nome della specializzazione e una per la struttura).
    final altezza = tester.getSize(find.byType(Card).first).height;
    expect(altezza, lessThan(90),
        reason: 'card alta ${altezza}px: la compattazione non ha avuto effetto');
  });
}
