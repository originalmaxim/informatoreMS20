import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/repositories/area_repository.dart';
import 'package:informatoreMS20/data/repositories/distretto_repository.dart';
import 'package:informatoreMS20/data/repositories/zona_repository.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';

/// Regressione: distretti, zone e aree si presentano in ordine **alfabetico**
/// ovunque (anagrafica medico, schermate da menu, filtri di Pianifica).
///
/// I repository ordinano per chiave — i distretti per `codice`, le aree per
/// id `A001`, le zone per ordine di inserimento — quindi senza ordinare nei
/// provider una lista "3 - Abbiategrasso" finirebbe dopo "12 - Zibido".
void main() {
  List<Distretto> distrettiDisordinati() => const [
        Distretto(
          codice: 1,
          nrDistretto: 10,
          nome: 'Zibido',
          codiceAsl: 1,
        ),
        Distretto(
          codice: 2,
          nrDistretto: 3,
          nome: 'Abbiategrasso',
          codiceAsl: 1,
        ),
        Distretto(
          codice: 3,
          nrDistretto: 7,
          nome: 'milano Centro',
          codiceAsl: 1,
        ),
      ];

  List<Zona> zoneDisordinate() => const [
        Zona(id: 'a', nome: 'Sud', coloreHex: '#000000'),
        Zona(id: 'b', nome: 'nord', coloreHex: '#000000'),
        Zona(id: 'c', nome: 'Est', coloreHex: '#000000'),
      ];

  List<Area> areeDisordinate() => const [
        Area(id: 'A002', nome: 'Zona turistica'),
        Area(id: 'A001', nome: 'abbiategrasso'),
        Area(id: 'A003', nome: 'Milano'),
      ];

  testWidgets('i distretti arrivano in ordine alfabetico di nome',
      (tester) async {
    final c = ProviderContainer(overrides: [
      distrettoRepositoryProvider.overrideWithValue(_RepoDistretti(distrettiDisordinati())),
    ]);
    addTearDown(c.dispose);

    final lista = await c.read(distrettoProvider.future);
    expect(lista.map((d) => d.nome), ['Abbiategrasso', 'milano Centro', 'Zibido']);
  });

  testWidgets('le zone arrivano in ordine alfabetico, senza distinguere '
      'maiuscole', (tester) async {
    final c = ProviderContainer(overrides: [
      zonaRepositoryProvider.overrideWithValue(_RepoZone(zoneDisordinate())),
    ]);
    addTearDown(c.dispose);

    final lista = await c.read(zoneProvider.future);
    expect(lista.map((z) => z.nome), ['Est', 'nord', 'Sud']);
  });

  testWidgets('le aree arrivano in ordine alfabetico, e il prossimo codice '
      'resta il massimo numerico', (tester) async {
    final c = ProviderContainer(overrides: [
      areaRepositoryProvider.overrideWithValue(_RepoAree(areeDisordinate())),
    ]);
    addTearDown(c.dispose);

    final lista = await c.read(areaProvider.future);
    expect(lista.map((a) => a.id), ['A001', 'A003', 'A002']);

    // Il codice nuovo dipende dal massimo numerico (A003 -> A004), non
    // dall'ordine della lista.
    expect(c.read(prossimoCodiceAreaProvider), 4);
  });

  testWidgets('la lista originale del repository non viene mutata a sorpresa',
      (tester) async {
    final repo = _RepoZone(zoneDisordinate());
    final c = ProviderContainer(overrides: [
      zonaRepositoryProvider.overrideWithValue(repo),
    ]);
    addTearDown(c.dispose);

    await c.read(zoneProvider.future);
    // Il repository restituisce una lista sua a ogni chiamata: l'ordinamento
    // del provider non deve cambiare l'ordine "interno" del repository.
    expect(repo.getAll().then((l) => l.first.nome), completion('Sud'));
  });
}

class _RepoDistretti implements DistrettoRepository {
  _RepoDistretti(this._list);
  final List<Distretto> _list;

  @override
  Future<List<Distretto>> getAll() async => List.of(_list);
  @override
  Future<List<Distretto>> getByAsl(int codiceAsl) async =>
      _list.where((d) => d.codiceAsl == codiceAsl).toList();
  @override
  Future<WriteResult> save(Distretto distretto) async =>
      const WriteResult(mutationId: '', synced: true);
  @override
  Future<WriteResult> update(Distretto distretto) async =>
      const WriteResult(mutationId: '', synced: true);
  @override
  Future<WriteResult> delete(int codice) async =>
      const WriteResult(mutationId: '', synced: true);
}

class _RepoZone implements ZonaRepository {
  _RepoZone(this._list);
  final List<Zona> _list;

  @override
  Future<List<Zona>> getAll() async => List.of(_list);
  @override
  Future<WriteResult> save(Zona zona) async =>
      const WriteResult(mutationId: '', synced: true);
  @override
  Future<WriteResult> delete(String id) async =>
      const WriteResult(mutationId: '', synced: true);
}

class _RepoAree implements AreaRepository {
  _RepoAree(this._list);
  final List<Area> _list;

  @override
  Future<List<Area>> getAll() async => List.of(_list);
  @override
  Future<WriteResult> save(Area area) async =>
      const WriteResult(mutationId: '', synced: true);
  @override
  Future<WriteResult> delete(String id) async =>
      const WriteResult(mutationId: '', synced: true);
}
