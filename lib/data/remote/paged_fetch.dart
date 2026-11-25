import 'package:informatoreMS20/data/remote/data_errors.dart';

/// Esito di una singola pagina.
class PageResult {
  final List<Map<String, dynamic>> rows;
  final int? total; // valorizzato solo quando richiesto
  const PageResult({required this.rows, this.total});
}

typedef PageFetcher = Future<PageResult> Function({
  required int from,
  required int to,
  required bool withCount,
});

/// Scarica TUTTE le righe di una tabella e verifica che siano tutte.
///
/// Il ciclo usa il **conteggio** dichiarato dal server, non la lunghezza della
/// pagina: così non dipende dal valore di `db-max-rows` configurato nel progetto.
Future<List<Map<String, dynamic>>> fetchAllPaged({
  required String table,
  required String pk,
  required PageFetcher fetchPage,
  int pageSize = 1000,
}) async {
  final first = await fetchPage(from: 0, to: pageSize - 1, withCount: true);
  final int? total = first.total;
  if (total == null) {
    throw DataException(
      'Conteggio non restituito dal server per la tabella "$table". '
      'Impossibile verificare che la lettura sia completa.',
    );
  }

  final rows = <Map<String, dynamic>>[...first.rows];

  while (rows.length < total) {
    final page = await fetchPage(
      from: rows.length,
      to: rows.length + pageSize - 1,
      withCount: false,
    );
    if (page.rows.isEmpty) {
      throw PartialDataException(
          table: table, expected: total, received: rows.length);
    }
    rows.addAll(page.rows);
  }

  if (rows.length != total) {
    throw PartialDataException(
        table: table, expected: total, received: rows.length);
  }

  // PK duplicate = pagine incoerenti (tipico di OFFSET senza ORDER BY stabile).
  final seen = <String>{};
  for (final row in rows) {
    final id = row[pk]?.toString();
    if (id == null || id.isEmpty) {
      throw DataException(
          'Riga senza chiave primaria "$pk" nella tabella "$table".');
    }
    if (!seen.add(id)) {
      throw DataException(
          'Chiave primaria duplicata "$id" nella tabella "$table": '
          'lettura paginata incoerente.');
    }
  }

  return rows;
}