import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/repositories/calendario_repository.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/filtri_pianifica_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/preferenze_provider.dart';
import 'package:informatoreMS20/presentation/providers/periodi_non_lavorativi_provider.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart'
    show datiVersionProvider;
import 'package:informatoreMS20/data/preferences/preferenze_store.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart'
    show AreeSelezionateNotifier;
import 'package:informatoreMS20/presentation/providers/asl_selezionate_provider.dart'
    show AslSelezionateNotifier;
import 'package:informatoreMS20/presentation/providers/distretti_selezionati_provider.dart'
    show DistrettiSelezionatiNotifier;
import 'package:informatoreMS20/presentation/providers/zone_selezionate_provider.dart'
    show ZoneSelezionateNotifier;

/// Regressione: in Pianifica i filtri Distretto / Zona / Area agiscono sulla
/// **generazione**, non sulla vista. Con un distretto selezionato lo scheduler
/// riceve solo i medici di quel distretto: i posti per giorno si riempiono con
/// loro, invece di essere presi da medici che poi la lista nasconde.
void main() {
  Medico medico(String id, String nome) => Medico(
        id: id,
        nome: nome,
        specializzazioneId: 's1',
        periodicitaGiorni: 30,
      );

  FasciaOraria fascia(String id, String medicoId, String zonaId,
          int distrettoId) =>
      FasciaOraria(
        id: id,
        idMedico: medicoId,
        nr: 0,
        minutiInizio: 9 * 60,
        minutiFine: 12 * 60,
        distrettoId: distrettoId,
        zonaId: zonaId,
      );

  final medici = [medico('m1', 'Alfa'), medico('m2', 'Beta')];
  final fasce = [
    fascia('f1', 'm1', 'z1', 1),
    fascia('f2', 'm2', 'z2', 2),
  ];

  /// Container con un repository vuoto (o con [esistenti]) e un solo medico
  /// al giorno: con un posto solo si vede subito CHI lo occupa.
  ProviderContainer container({
    Set<int> asl = const {},
    Set<int> distretti = const {},
    Set<String> zone = const {},
    Set<String> aree = const {},
    List<CalendarioAppuntamento> esistenti = const [],
  }) {
    return ProviderContainer(
      overrides: [
        mediciProvider.overrideWith((ref) async => medici),
        fasceOrarieProvider.overrideWith((ref) async => fasce),
        distrettoProvider.overrideWith(
          (ref) async => const [
            Distretto(codice: 1, nrDistretto: 1, nome: 'Uno', codiceAsl: 1),
            Distretto(codice: 2, nrDistretto: 2, nome: 'Due', codiceAsl: 2),
          ],
        ),
        periodiNonLavorativiProvider.overrideWith((ref) async => const []),
        calendarioRepositoryProvider
            .overrideWithValue(_RepoAppuntamenti(esistenti)),
        maxMediciPerGiornoProvider.overrideWith((ref) => _MaxUno()),
        aslPianificaProvider.overrideWith(
          (ref) => AslSelezionateNotifier()..replaceAll(asl),
        ),
        distrettiPianificaProvider.overrideWith(
          (ref) => DistrettiSelezionatiNotifier()..replaceAll(distretti),
        ),
        zonePianificaProvider.overrideWith(
          (ref) => ZoneSelezionateNotifier()..replaceAll(zone),
        ),
        areePianificaProvider.overrideWith(
          (ref) => AreeSelezionateNotifier()..replaceAll(aree),
        ),
      ],
    );
  }

  test('senza filtri genera proposte per entrambi i medici', () async {
    final c = container();
    addTearDown(c.dispose);

    final proposte = (await c.read(calendarioProvider.future))
        .where((a) => a.stato == StatoCalendario.proposto);
    expect(proposte.map((a) => a.medicoId).toSet(), {'m1', 'm2'});
  });

  test('distretto 1: proposte solo per il medico del distretto 1', () async {
    final c = container(distretti: {1});
    addTearDown(c.dispose);

    final proposte = (await c.read(calendarioProvider.future))
        .where((a) => a.stato == StatoCalendario.proposto)
        .toList();
    expect(proposte, isNotEmpty);
    expect(
      proposte.map((a) => a.medicoId).toSet(),
      {'m1'},
      reason: 'm2 è del distretto 2: non deve ricevere proposte',
    );
  });

  test('ASL 1: proposte solo per il medico della ASL 1', () async {
    final c = container(asl: {1});
    addTearDown(c.dispose);

    final proposte = (await c.read(calendarioProvider.future))
        .where((a) => a.stato == StatoCalendario.proposto)
        .toList();
    expect(proposte, isNotEmpty);
    expect(
      proposte.map((a) => a.medicoId).toSet(),
      {'m1'},
      reason: 'la ASL si risolve dal distretto della fascia: m2 è in ASL 2',
    );
  });

  test('zona e area sono filtri AND, come il distretto', () async {
    final c = container(zone: {'z2'});
    addTearDown(c.dispose);
    final perZona = (await c.read(calendarioProvider.future))
        .where((a) => a.stato == StatoCalendario.proposto);
    expect(perZona.map((a) => a.medicoId).toSet(), {'m2'});
    c.dispose();

    // Area "A002" non esiste su nessuna fascia principale: nessuno passa.
    final c2 = container(aree: {'A002'});
    addTearDown(c2.dispose);
    final perArea = (await c2.read(calendarioProvider.future))
        .where((a) => a.stato == StatoCalendario.proposto);
    expect(perArea, isEmpty);
  });

  test('il filtro vale anche sulla singola fascia: un medico con fasce in '
      'distretti diversi riceve la proposta solo sulla fascia filtrata',
      () async {
    // Caso reale: il medico ha la nr=0 nel distretto 12 e la nr=1 nel 27.
    // Filtrando il 12 il medico passa (fascia principale), ma la proposta
    // deve nascere sulla fascia del 12: prima lo scheduler poteva scegliere
    // la nr=1 (indirizzo del 27) e la card mostrava la sede sbagliata.
    final m = medico('m1', 'Alfa');
    final f12 = fascia('f12', 'm1', 'z1', 12); // nr=0
    final f27 = FasciaOraria(
      id: 'f27',
      idMedico: 'm1',
      nr: 1,
      minutiInizio: 15 * 60,
      minutiFine: 18 * 60,
      distrettoId: 27,
      zonaId: 'z2',
    );

    final c = ProviderContainer(
      overrides: [
        mediciProvider.overrideWith((ref) async => [m]),
        fasceOrarieProvider.overrideWith((ref) async => [f12, f27]),
        distrettoProvider.overrideWith(
          (ref) async => const [
            Distretto(codice: 12, nrDistretto: 12, nome: 'Dodici', codiceAsl: 1),
            Distretto(codice: 27, nrDistretto: 27, nome: 'Ventisette', codiceAsl: 1),
          ],
        ),
        periodiNonLavorativiProvider.overrideWith((ref) async => const []),
        calendarioRepositoryProvider
            .overrideWithValue(_RepoAppuntamenti(const [])),
        maxMediciPerGiornoProvider.overrideWith((ref) => _MaxUno()),
        distrettiPianificaProvider.overrideWith(
          (ref) => DistrettiSelezionatiNotifier()..replaceAll({12}),
        ),
      ],
    );
    addTearDown(c.dispose);

    final proposte = (await c.read(calendarioProvider.future))
        .where((a) => a.stato == StatoCalendario.proposto)
        .toList();
    expect(proposte, isNotEmpty);
    for (final p in proposte) {
      expect(p.fasciaOrariaId, 'f12',
          reason: 'filtro sul 12: nessuna proposta sulla fascia del 27');
    }
  });

  test('se la fascia filtrata non è valida quel giorno non si ripiega su '
      'un\'altra fascia del medico', () async {
    // La nr=0 (distretto 12) vale solo il lunedì; la nr=1 (distretto 27) tutti
    // i giorni. Filtrando il 12 in un martedì non c'è una fascia utilizzabile:
    // meglio nessuna proposta che una nel distretto 27.
    final m = medico('m1', 'Alfa');
    final f12 = FasciaOraria(
      id: 'f12',
      idMedico: 'm1',
      nr: 0,
      minutiInizio: 9 * 60,
      minutiFine: 12 * 60,
      distrettoId: 12,
      zonaId: 'z1',
      giorniSettimana: const [GiornoSettimana.lunedi],
    );
    final f27 = FasciaOraria(
      id: 'f27',
      idMedico: 'm1',
      nr: 1,
      minutiInizio: 15 * 60,
      minutiFine: 18 * 60,
      distrettoId: 27,
      zonaId: 'z2',
    );

    final c = ProviderContainer(
      overrides: [
        mediciProvider.overrideWith((ref) async => [m]),
        fasceOrarieProvider.overrideWith((ref) async => [f12, f27]),
        periodiNonLavorativiProvider.overrideWith((ref) async => const []),
        calendarioRepositoryProvider
            .overrideWithValue(_RepoAppuntamenti(const [])),
        maxMediciPerGiornoProvider.overrideWith((ref) => _MaxUno()),
        // Un solo giorno: martedì 3 marzo 2026.
        calendarioRangeProvider.overrideWith(
          (ref) => CalendarioRangeNotifier()
            ..setRange(DateTime(2026, 3, 3), DateTime(2026, 3, 3)),
        ),
        distrettiPianificaProvider.overrideWith(
          (ref) => DistrettiSelezionatiNotifier()..replaceAll({12}),
        ),
      ],
    );
    addTearDown(c.dispose);

    final proposte = (await c.read(calendarioProvider.future))
        .where((a) => a.stato == StatoCalendario.proposto);
    expect(proposte, isEmpty,
        reason: 'la fascia del 27 non è ammessa dal filtro sul 12');
  });

  test('i concordati già in tabella restano anche se il medico è escluso '
      'dai filtri', () async {
    final concordato = CalendarioAppuntamento(
      id: 'concordato',
      medicoId: 'm2', // distretto 2, escluso dal filtro
      data: DateTime.now().add(const Duration(days: 3)),
      stato: StatoCalendario.concordato,
      fasciaOrariaId: 'f2',
    );
    final c = container(distretti: {1}, esistenti: [concordato]);
    addTearDown(c.dispose);

    final lista = await c.read(calendarioProvider.future);
    final trovato = lista.where((a) => a.id == 'concordato');
    expect(trovato, hasLength(1),
        reason: 'una riga in tabella non si nasconde per un filtro');
    // Le proposte, invece, arrivano solo dal medico del distretto 1.
    final proposte = lista.where((a) => a.stato == StatoCalendario.proposto);
    expect(proposte.map((a) => a.medicoId).toSet(), {'m1'});
  });

  test('due righe identiche in tabella restano due (doppio inserimento)', () async {
    // Regressione: l'unione usava una mappa "una riga per medico+giorno" con
    // la priorità dello stato. Due righe identiche hanno la stessa priorità,
    // quindi la seconda veniva scartata: la lista ne mostrava una sola e le
    // due ricomparivano al primo ricalcolo (cambio filtri). Due righe in
    // tabella sono due appuntamenti e vanno mostrate tutte e due, così si
    // possono cancellare.
    final data = DateTime.now().add(const Duration(days: 5));
    CalendarioAppuntamento riga(String id) => CalendarioAppuntamento(
          id: id,
          medicoId: 'm1',
          data: DateTime(data.year, data.month, data.day, 9, 0),
          stato: StatoCalendario.concordato,
          fasciaOrariaId: 'f1',
        );

    final c = container(
      distretti: {1},
      esistenti: [riga('doppio-1'), riga('doppio-2')],
    );
    addTearDown(c.dispose);

    final lista = await c.read(calendarioProvider.future);
    expect(
      lista.where((a) => a.id == 'doppio-1' || a.id == 'doppio-2'),
      hasLength(2),
      reason: 'un doppio inserimento si vede: serve per poterlo cancellare',
    );
    // Anche ricalcolando (come fa il cambio dei filtri) restano due.
    c.read(datiVersionProvider.notifier).update((v) => v + 1);
    final ricalcolata = await c.read(calendarioProvider.future);
    expect(
      ricalcolata.where((a) => a.id == 'doppio-1' || a.id == 'doppio-2'),
      hasLength(2),
    );
  });

  test('una riga in tabella esclude la proposta dello stesso giorno, e la '
      'proposta non viene duplicata', () async {
    final data = DateTime.now().add(const Duration(days: 4));
    final concordato = CalendarioAppuntamento(
      id: 'concordato',
      medicoId: 'm1',
      data: DateTime(data.year, data.month, data.day, 9, 0),
      stato: StatoCalendario.concordato,
      fasciaOrariaId: 'f1',
    );
    final c = container(distretti: {1}, esistenti: [concordato]);
    addTearDown(c.dispose);

    final lista = await c.read(calendarioProvider.future);
    expect(lista.where((a) => a.id == 'concordato'), hasLength(1));
    // Nessuna proposta per m1 in quel giorno, e nessun proposto con lo stesso
    // id ripetuto (l'id effimero dello scheduler non deve comparire due volte).
    final proposti = lista.where((a) => a.stato == StatoCalendario.proposto);
    expect(
      proposti.any((a) => a.medicoId == 'm1' && a.soloData == concordato.soloData),
      isFalse,
    );
    expect(proposti.map((a) => a.id).toSet(), hasLength(proposti.length));
  });
}

/// Un solo posto al giorno.
class _MaxUno extends MaxMediciPerGiornoNotifier {
  _MaxUno() : super(_StoreVuoto(), 'test');

  @override
  int get state => 1;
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
  _RepoAppuntamenti(this.lista);
  final List<CalendarioAppuntamento> lista;

  @override
  Future<List<CalendarioAppuntamento>> getAll() async => lista;

  @override
  Future<WriteResult> save(CalendarioAppuntamento appuntamento) async =>
      const WriteResult(mutationId: '', synced: true);

  @override
  Future<WriteResult> update(CalendarioAppuntamento appuntamento) async =>
      const WriteResult(mutationId: '', synced: true);

  @override
  Future<WriteResult> updateStato(String id, StatoCalendario nuovoStato) async =>
      const WriteResult(mutationId: '', synced: true);

  @override
  Future<WriteResult> delete(String id) async =>
      const WriteResult(mutationId: '', synced: true);
}
