import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/mutation.dart';

/// Implementazione SQLite di [LocalStore].
///
/// Due tabelle, con ruoli rigorosamente separati:
/// - `cache` contiene SOLO l'ultima istantanea del server (nessuna modifica
///   pendente);
/// - `mutazioni` contiene SOLO le operazioni non ancora inviate, in ordine.
class SqliteStore implements LocalStore {
  SqliteStore({DatabaseFactory? factory, String? path}) {
    _factory = factory ?? databaseFactory;
    _path = path;
  }

  late final DatabaseFactory _factory;
  String? _path; // override per i test (es. `inMemoryDatabasePath`)
  Database? _db;

  static const String _dbName = 'informatore_dati.db';
  static const int _dbVersion = 1;

  Future<Database> _open() async {
    if (_db != null) return _db!;
    final String dbPath;
    if (_path != null) {
      dbPath = _path!;
      // Su desktop il percorso è esplicito e la cartella può non esistere.
      final dir = p.dirname(dbPath);
      if (!await Directory(dir).exists()) {
        await Directory(dir).create(recursive: true);
      }
    } else {
      // Su Android/iOS/macOS `getDatabasesPath()` è la cartella dati dell'app.
      final dir = await _factory.getDatabasesPath();
      dbPath = p.join(dir, _dbName);
    }
    _db = await _factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: _dbVersion,
        onCreate: (db, version) => _createSchema(db),
        onUpgrade: (db, oldVersion, newVersion) async {
          // Cambio di formato: si riparte pulito. La coda va persa di proposito
          // (formato non compatibile) e va segnalato nel CHANGELOG.
          await db.execute('drop table if exists cache');
          await db.execute('drop table if exists mutazioni');
          await _createSchema(db);
        },
      ),
    );
    return _db!;
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      create table cache (
        table_name text primary key,
        payload    text not null,
        row_count  integer not null,
        updated_at text not null
      )
    ''');
    await db.execute('''
      create table mutazioni (
        seq integer primary key autoincrement,
        id text not null unique,
        table_name text not null,
        pk_col text not null,
        tipo text not null,
        riga_pk text,
        filtro_col text,
        filtro_val text,
        payload text not null,
        created_at text not null,
        tentativi integer not null default 0,
        stato text not null default 'pending',
        ultimo_errore text
      )
    ''');
    await db.execute('create index idx_mutazioni_seq on mutazioni (seq)');
    await db.execute('create index idx_mutazioni_stato on mutazioni (stato)');
  }

  // ------------------------------------------------------------------ cache

  @override
  Future<void> putSnapshot(String table, List<Map<String, dynamic>> rows) async {
    final db = await _open();
    await db.insert(
      'cache',
      {
        'table_name': table,
        'payload': jsonEncode(rows),
        'row_count': rows.length,
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<CachedRows?> getSnapshot(
    String table, {
    required Duration maxAge,
  }) async {
    final db = await _open();
    final result = await db.query('cache',
        where: 'table_name = ?', whereArgs: [table], limit: 1);
    if (result.isEmpty) return null;

    final row = result.first;
    final updatedAt = DateTime.parse(row['updated_at'] as String);
    if (DateTime.now().difference(updatedAt) > maxAge) {
      await clearSnapshot(table);
      return null; // troppo vecchia: meglio l'errore che dati fuorvianti
    }

    try {
      final decoded = jsonDecode(row['payload'] as String) as List<dynamic>;
      final rows =
          decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (rows.length != (row['row_count'] as int)) {
        await clearSnapshot(table);
        return null; // cache corrotta: non va servita
      }
      return CachedRows(rows, updatedAt);
    } catch (_) {
      await clearSnapshot(table);
      return null;
    }
  }

  @override
  Future<void> clearSnapshot(String table) async {
    final db = await _open();
    await db.delete('cache', where: 'table_name = ?', whereArgs: [table]);
  }

  // --------------------------------------------------------------- mutazioni

  @override
  Future<void> enqueue(Mutation m) async {
    final db = await _open();
    await db.insert('mutazioni', {
      'id': m.id,
      'table_name': m.table,
      'pk_col': m.pkCol,
      'tipo': m.tipo.name,
      'riga_pk': m.rigaPk,
      'filtro_col': m.filtroCol,
      'filtro_val': m.filtroVal,
      'payload': jsonEncode(m.payload),
      'created_at': m.createdAt.toIso8601String(),
      'tentativi': m.tentativi,
      'stato': m.stato,
      'ultimo_errore': m.ultimoErrore,
    });
  }

  @override
  Future<List<Mutation>> pendingMutations() async {
    final db = await _open();
    final rows = await db.query('mutazioni',
        where: 'stato = ?', whereArgs: ['pending'], orderBy: 'seq asc');
    return rows.map(_toMutation).toList();
  }

  @override
  Future<List<Mutation>> failedMutations() async {
    final db = await _open();
    final rows = await db.query('mutazioni',
        where: 'stato = ?', whereArgs: ['failed'], orderBy: 'seq asc');
    return rows.map(_toMutation).toList();
  }

  @override
  Future<int> pendingCount() async {
    final db = await _open();
    final result = await db.rawQuery(
        "select count(*) as c from mutazioni where stato = 'pending'");
    return Sqflite.firstIntValue(result) ?? 0;
  }

  @override
  Future<int> failedCount() async {
    final db = await _open();
    final result = await db.rawQuery(
        "select count(*) as c from mutazioni where stato = 'failed'");
    return Sqflite.firstIntValue(result) ?? 0;
  }

  @override
  Future<Mutation?> mutationById(String id) async {
    final db = await _open();
    final rows = await db
        .query('mutazioni', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return null;
    return _toMutation(rows.first);
  }

  @override
  Future<void> removeMutation(String id) async {
    final db = await _open();
    await db.delete('mutazioni', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> markFailed(String id, String errore) async {
    final db = await _open();
    await db.update(
      'mutazioni',
      {'stato': 'failed', 'ultimo_errore': errore},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> incrementAttempts(String id) async {
    final db = await _open();
    await db.rawUpdate(
        'update mutazioni set tentativi = tentativi + 1 where id = ?', [id]);
  }

  @override
  Future<void> requeueFailed(String id) async {
    final db = await _open();
    await db.update(
      'mutazioni',
      {'stato': 'pending', 'tentativi': 0, 'ultimo_errore': null},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  @override
  Future<void> clearMutations() async {
    final db = await _open();
    await db.delete('mutazioni');
  }

  Mutation _toMutation(Map<String, Object?> r) {
    return Mutation(
      id: r['id'] as String,
      table: r['table_name'] as String,
      pkCol: r['pk_col'] as String,
      tipo: TipoMutazione.values.byName(r['tipo'] as String),
      rigaPk: r['riga_pk'] as String?,
      filtroCol: r['filtro_col'] as String?,
      filtroVal: r['filtro_val'] as String?,
      payload:
          Map<String, dynamic>.from(jsonDecode(r['payload'] as String) as Map),
      createdAt: DateTime.parse(r['created_at'] as String),
      tentativi: r['tentativi'] as int,
      stato: r['stato'] as String,
      ultimoErrore: r['ultimo_errore'] as String?,
    );
  }
}