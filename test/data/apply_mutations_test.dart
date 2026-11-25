import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/store/row_view.dart';

void main() {
  const table = 'medici';
  const pk = 'id';

  Mutation upsert(String id, {String nome = 'X'}) =>
      Mutation.upsert(table, pk, {'id': id, 'nome': nome});
  Mutation update(String id, Map<String, dynamic> values) =>
      Mutation.update(table, pk, id, values);
  Mutation delete(String id) => Mutation.delete(table, pk, id);

  final snapshot = [
    {'id': 'm1', 'nome': 'Uno', 'extra': 'a'},
    {'id': 'm2', 'nome': 'Due', 'extra': 'b'},
  ];

  test('upsert nuova riga la aggiunge; esistente la sostituisce', () {
    var vista = applyMutations(
      table: table,
      pkCol: pk,
      snapshot: snapshot,
      mutazioni: [upsert('m3', nome: 'Tre')],
    );
    expect(vista.length, 3);
    expect(vista.last['id'], 'm3');

    vista = applyMutations(
      table: table,
      pkCol: pk,
      snapshot: snapshot,
      mutazioni: [upsert('m1', nome: 'Uno modificato')],
    );
    expect(vista.length, 2);
    expect(vista.first['nome'], 'Uno modificato');
    // upsert sostituisce l'intera riga
    expect(vista.first.containsKey('extra'), isFalse);
  });

  test('update parziale cambia solo i campi indicati', () {
    final vista = applyMutations(
      table: table,
      pkCol: pk,
      snapshot: snapshot,
      mutazioni: [update('m2', {'nome': 'Due nuovo'})],
    );
    final m2 = vista.firstWhere((r) => r['id'] == 'm2');
    expect(m2['nome'], 'Due nuovo');
    expect(m2['extra'], 'b');
  });

  test('update su riga assente non lancia: la crea', () {
    final vista = applyMutations(
      table: table,
      pkCol: pk,
      snapshot: snapshot,
      mutazioni: [update('m9', {'nome': 'Nuovo'})],
    );
    final m9 = vista.firstWhere((r) => r['id'] == 'm9');
    expect(m9['nome'], 'Nuovo');
  });

  test('delete rimuove la riga', () {
    final vista = applyMutations(
      table: table,
      pkCol: pk,
      snapshot: snapshot,
      mutazioni: [delete('m1')],
    );
    expect(vista.map((r) => r['id']), ['m2']);
  });

  test('deleteWhere rimuove tutte le righe del medico', () {
    final fasce = [
      {'id': 'f1', 'idMedico': 'm1'},
      {'id': 'f2', 'idMedico': 'm1'},
      {'id': 'f3', 'idMedico': 'm2'},
    ];
    final vista = applyMutations(
      table: 'fasceOrarie',
      pkCol: pk,
      snapshot: fasce,
      mutazioni: [
        Mutation.deleteWhere('fasceOrarie', pk, 'idMedico', 'm1'),
      ],
    );
    expect(vista.map((r) => r['id']), ['f3']);
  });

  test('sequenza mista: l\'ordine della coda è rispettato', () {
    final vista = applyMutations(
      table: table,
      pkCol: pk,
      snapshot: snapshot,
      mutazioni: [
        upsert('m3', nome: 'Tre'),
        update('m3', {'nome': 'Tre aggiornato'}),
        delete('m1'),
      ],
    );
    expect(vista.map((r) => r['id']), ['m2', 'm3']);
    expect(vista.firstWhere((r) => r['id'] == 'm3')['nome'], 'Tre aggiornato');
  });

  test('mutazioni di altre tabelle sono ignorate', () {
    final vista = applyMutations(
      table: table,
      pkCol: pk,
      snapshot: snapshot,
      mutazioni: [Mutation.delete('zone', pk, 'm1')],
    );
    expect(vista.length, 2);
  });
}