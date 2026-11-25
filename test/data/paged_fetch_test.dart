import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/data/remote/paged_fetch.dart';

/// Costruisce righe finte con PK crescente a partire da [start].
List<Map<String, dynamic>> _rows(int start, int count) => [
      for (var i = start; i < start + count; i++) {'id': 'r$i'},
    ];

void main() {
  group('fetchAllPaged', () {
    test('3 pagine da 100 su totale 250 → 250 righe', () async {
      final server = _rows(0, 250);
      final rows = await fetchAllPaged(
        table: 't',
        pk: 'id',
        pageSize: 100,
        fetchPage: ({required int from, required int to, required bool withCount}) async {
          final end = (to + 1).clamp(0, server.length);
          final page = from >= server.length
              ? <Map<String, dynamic>>[]
              : server.sublist(from, end);
          return PageResult(rows: page, total: withCount ? 250 : null);
        },
      );
      expect(rows.length, 250);
      expect(rows.first['id'], 'r0');
      expect(rows.last['id'], 'r249');
    });

    test('server che dichiara 250 e si ferma a 150 → PartialDataException',
        () async {
      final server = _rows(0, 150);
      expect(
        () => fetchAllPaged(
          table: 't',
          pk: 'id',
          pageSize: 100,
          fetchPage: ({required int from, required int to, required bool withCount}) async {
            final end = (to + 1).clamp(0, server.length);
            final page = from >= server.length
                ? <Map<String, dynamic>>[]
                : server.sublist(from, end);
            return PageResult(rows: page, total: withCount ? 250 : null);
          },
        ),
        throwsA(isA<PartialDataException>()),
      );
    });

    test('server che ignora max-rows: il ciclo termina per conteggio', () async {
      // Ogni pagina restituisce al massimo 40 righe a prescindere dal range.
      final server = _rows(0, 90);
      var calls = 0;
      final rows = await fetchAllPaged(
        table: 't',
        pk: 'id',
        pageSize: 100,
        fetchPage: ({required int from, required int to, required bool withCount}) async {
          calls++;
          final end = (from + 40).clamp(0, server.length);
          final page = from >= server.length
              ? <Map<String, dynamic>>[]
              : server.sublist(from, end);
          return PageResult(rows: page, total: withCount ? 90 : null);
        },
      );
      expect(rows.length, 90);
      expect(calls, greaterThan(1));
    });

    test('due pagine con la stessa PK → DataException', () async {
      expect(
        () => fetchAllPaged(
          table: 't',
          pk: 'id',
          pageSize: 2,
          fetchPage: ({required int from, required int to, required bool withCount}) async {
            return PageResult(
              rows: [
                {'id': 'a'},
                {'id': 'a'},
              ],
              total: withCount ? 2 : null,
            );
          },
        ),
        throwsA(isA<DataException>()),
      );
    });

    test('conteggio assente dal server → DataException', () async {
      expect(
        () => fetchAllPaged(
          table: 't',
          pk: 'id',
          fetchPage: ({required int from, required int to, required bool withCount}) async {
            return const PageResult(rows: [], total: null);
          },
        ),
        throwsA(isA<DataException>()),
      );
    });
  });
}