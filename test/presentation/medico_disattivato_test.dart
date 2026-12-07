import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/data/repositories/calendario_repository.dart';
import 'package:informatoreMS20/data/preferences/preferenze_store.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/periodi_non_lavorativi_provider.dart';
import 'package:informatoreMS20/presentation/providers/preferenze_provider.dart';
import 'package:informatoreMS20/presentation/screens/medici_list_screen.dart';

/// Regressione: il medico ha un proprio interruttore (`medici.disattivato`),
/// distinto dalla singola fascia disattivata (`fasceOrarie.isFittizia`).
///
/// - Un medico disattivato non riceve proposte in Pianifica.
/// - Gli appuntamenti che ha già in tabella restano visibili (non si nasconde
///   la storia).
/// - Non si può aggiungere un appuntamento nuovo a un medico disattivato.
/// - Un medico attivo con tutte le fasce disattive NON viene proposto, ma
///   resta salvabile un appuntamento manuale su quelle fasce.
void main() {
  Medico medico(String id, String nome, {bool disattivato = false}) => Medico(
        id: id,
        nome: nome,
        specializzazioneId: 's1',
        periodicitaGiorni: 30,
        disattivato: disattivato,
      );

  FasciaOraria fascia(String id, String medicoId, {bool disattivata = false}) =>
      FasciaOraria(
        id: id,
        idMedico: medicoId,
        nr: 0,
        minutiInizio: 9 * 60,
        minutiFine: 12 * 60,
        distrettoId: 1,
        zonaId: 'z1',
        isFittizia: disattivata,
      );

  group('Pianifica', () {
    ProviderContainer container({
      required List<Medico> medici,
      required List<FasciaOraria> fasce,
      List<CalendarioAppuntamento> esistenti = const [],
    }) {
      return ProviderContainer(overrides: [
        mediciProvider.overrideWith((ref) async => medici),
        fasceOrarieProvider.overrideWith((ref) async => fasce),
        periodiNonLavorativiProvider.overrideWith((ref) async => const []),
        maxMediciPerGiornoProvider.overrideWith((ref) => _MaxOtto()),
        calendarioRepositoryProvider
            .overrideWithValue(_RepoAppuntamenti(esistenti)),
      ]);
    }

    test('un medico disattivato non riceve proposte', () async {
      final c = container(
        medici: [
          medico('attivo', 'Alfa'),
          medico('spento', 'Beta', disattivato: true),
        ],
        fasce: [fascia('f1', 'attivo'), fascia('f2', 'spento')],
      );
      addTearDown(c.dispose);

      final proposte = (await c.read(calendarioProvider.future))
          .where((a) => a.stato == StatoCalendario.proposto);

      expect(proposte, isNotEmpty);
      expect(proposte.map((a) => a.medicoId).toSet(), {'attivo'});
    });

    test('gli appuntamenti già in tabella di un medico disattivato restano',
        () async {
      final concordato = CalendarioAppuntamento(
        id: 'vecchio',
        medicoId: 'spento',
        data: DateTime.now().add(const Duration(days: 5)),
        stato: StatoCalendario.concordato,
        fasciaOrariaId: 'f2',
      );
      final c = container(
        medici: [medico('spento', 'Beta', disattivato: true)],
        fasce: [fascia('f2', 'spento')],
        esistenti: [concordato],
      );
      addTearDown(c.dispose);

      final lista = await c.read(calendarioProvider.future);

      expect(lista.where((a) => a.id == 'vecchio'), hasLength(1),
          reason: 'si nasconde il medico dalla pianificazione, non la storia');
    });

    test('un medico attivo con tutte le fasce disattive non è proposto, '
        'ma le sue fasce restano usabili', () async {
      final fasce = [fascia('f1', 'm1', disattivata: true)];
      final c = container(
        medici: [medico('m1', 'Alfa')],
        fasce: fasce,
      );
      addTearDown(c.dispose);

      final proposte = (await c.read(calendarioProvider.future))
          .where((a) => a.stato == StatoCalendario.proposto);
      expect(proposte, isEmpty,
          reason: 'con sole fasce disattive non c\'è nulla da proporre');

      // La fascia esiste ancora ed è selezionabile (non è `deleted`): è ciò
      // che permette di inserire un appuntamento manuale su di essa.
      final visibili = await c.read(fasceOrarieProvider.future);
      expect(visibili.map((f) => f.id), contains('f1'));
    });
  });

  group('salvaAppuntamentoProvider', () {
    ProviderContainer container(
      List<Medico> medici, {
      List<CalendarioAppuntamento> esistenti = const [],
    }) {
      return ProviderContainer(overrides: [
        mediciProvider.overrideWith((ref) async => medici),
        fasceOrarieProvider.overrideWith((ref) async => const []),
        calendarioRepositoryProvider
            .overrideWithValue(_RepoAppuntamenti(esistenti)),
      ]);
    }

    test('rifiuta un appuntamento nuovo su un medico disattivato', () async {      final c = container([medico('spento', 'Beta', disattivato: true)]);
      addTearDown(c.dispose);

      final nuovo = CalendarioAppuntamento(
        id: 'nuovo',
        medicoId: 'spento',
        data: DateTime.now().add(const Duration(days: 2)),
        stato: StatoCalendario.concordato,
      );

      await expectLater(
        c.read(salvaAppuntamentoProvider)(nuovo),
        throwsA(isA<RejectedWriteException>()),
      );
    });

    test('accetta ancora il salvataggio di una riga già in tabella', () async {
      final esistente = CalendarioAppuntamento(
        id: 'vecchio',
        medicoId: 'spento',
        data: DateTime.now().add(const Duration(days: 2)),
        stato: StatoCalendario.concordato,
      );
      final c = container(
        [medico('spento', 'Beta', disattivato: true)],
        esistenti: [esistente],
      );
      addTearDown(c.dispose);

      // La modifica è su una riga che esiste: deve passare (la storia si
      // corregge anche se il medico è spento).
      final result = await c.read(salvaAppuntamentoProvider)(
        esistente.copyWith(stato: StatoCalendario.fatto),
      );
      expect(result, isNotNull);
    });

    test('accetta un nuovo appuntamento su un medico attivo', () async {
      final c = container([medico('attivo', 'Alfa')]);
      addTearDown(c.dispose);

      final nuovo = CalendarioAppuntamento(
        id: 'nuovo',
        medicoId: 'attivo',
        data: DateTime.now().add(const Duration(days: 2)),
        stato: StatoCalendario.concordato,
      );

      final result = await c.read(salvaAppuntamentoProvider)(nuovo);
      expect(result, isNotNull);
    });
  });

  group('mediciAttiviProvider', () {
    test('filtra i disattivati e lascia i nomi degli spenti in medicoById',
        () async {
      final c = ProviderContainer(overrides: [
        mediciProvider.overrideWith(
          (ref) async => [
            medico('a', 'Attivo'),
            medico('s', 'Spento', disattivato: true),
          ],
        ),
      ]);
      addTearDown(c.dispose);

      final attivi = await c.read(mediciAttiviProvider.future);
      expect(attivi.map((m) => m.id), ['a']);

      // Il nome di uno spento deve restare risolvibile per gli appuntamenti
      // storici.
      final perId = c.read(medicoByIdProvider);
      expect(perId['s']?.nome, 'Spento');
    });
  });

  group('scheda Medici', () {
    Widget app(List<Medico> medici) => ProviderScope(
          overrides: [
            mediciProvider.overrideWith((ref) async => medici),
            fasceOrarieProvider.overrideWith((ref) async => const []),
          ],
          child: const MaterialApp(home: MediciListScreen()),
        );

    testWidgets('di base nasconde i disattivati; il pulsante li fa comparire',
        (tester) async {
      await tester.pumpWidget(app([
        medico('a', 'Attivo Uno'),
        medico('s', 'Spento Due', disattivato: true),
      ]));
      await tester.pumpAndSettle();

      expect(find.text('Attivo Uno'), findsOneWidget);
      expect(find.text('Spento Due'), findsNothing,
          reason: 'i disattivati sono nascosti di base');

      await tester.tap(find.byTooltip('Mostra anche i medici disattivati'));
      await tester.pumpAndSettle();

      expect(find.text('Spento Due'), findsOneWidget);
      expect(find.text('Disattivato'), findsOneWidget);
    });
  });
}

/// Otto posti al giorno: abbastanza da non dipendere dal caso.
class _MaxOtto extends MaxMediciPerGiornoNotifier {
  _MaxOtto() : super(_StoreVuoto(), 'test');

  @override
  int get state => 8;
  @override
  set state(int value) {}
}

class _StoreVuoto implements PreferenzeStore {
  @override
  String? leggi(String chiave) => null;
  @override
  Future<void> scrivi(String chiave, String valore) async {}
}

class _RepoAppuntamenti implements CalendarioRepository {
  _RepoAppuntamenti(List<CalendarioAppuntamento> iniziali)
      : lista = List<CalendarioAppuntamento>.from(iniziali);
  final List<CalendarioAppuntamento> lista;

  @override
  Future<List<CalendarioAppuntamento>> getAll() async => lista;

  @override
  Future<WriteResult> save(CalendarioAppuntamento a) async {
    lista.add(a);
    return const WriteResult(mutationId: 's', synced: true);
  }

  @override
  Future<WriteResult> update(CalendarioAppuntamento a) async =>
      const WriteResult(mutationId: 'u', synced: true);

  @override
  Future<WriteResult> updateStato(String id, StatoCalendario stato) async =>
      const WriteResult(mutationId: 'st', synced: true);

  @override
  Future<WriteResult> delete(String id) async =>
      const WriteResult(mutationId: 'd', synced: true);
}
