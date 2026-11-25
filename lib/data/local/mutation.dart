import 'package:uuid/uuid.dart';

/// Tipo di operazione in coda.
enum TipoMutazione { upsert, update, delete, deleteWhere }

/// Una operazione non ancora inviata al server.
class Mutation {
  const Mutation({
    required this.id,
    required this.table,
    required this.pkCol,
    required this.tipo,
    required this.payload,
    required this.createdAt,
    this.rigaPk,
    this.filtroCol,
    this.filtroVal,
    this.tentativi = 0,
    this.stato = 'pending',
    this.ultimoErrore,
  });

  final String id;
  final String table;
  final String pkCol;
  final TipoMutazione tipo;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  final String? rigaPk; // upsert / update / delete
  final String? filtroCol; // deleteWhere
  final String? filtroVal;

  final int tentativi;
  final String stato; // 'pending' | 'failed'
  final String? ultimoErrore;

  bool get isFailed => stato == 'failed';

  bool get needsNetworkTable =>
      tipo == TipoMutazione.upsert ||
      tipo == TipoMutazione.update ||
      tipo == TipoMutazione.delete;

  // ---------------------------------------------------------------- factory

  /// Inserimento o sostituzione completa della riga (upsert sulla PK).
  factory Mutation.upsert(
    String table,
    String pkCol,
    Map<String, dynamic> json,
  ) {
    final pk = json[pkCol];
    if (pk == null || pk.toString().isEmpty) {
      throw ArgumentError(
        'Mutation.upsert: payload privo della chiave primaria "$pkCol" '
        'per la tabella "$table".',
      );
    }
    final now = DateTime.now();
    return Mutation(
      id: const Uuid().v4(),
      table: table,
      pkCol: pkCol,
      tipo: TipoMutazione.upsert,
      payload: json,
      createdAt: now,
      rigaPk: pk.toString(),
    );
  }

  /// Aggiornamento parziale di una riga esistente.
  factory Mutation.update(
    String table,
    String pkCol,
    String id,
    Map<String, dynamic> values,
  ) {
    return Mutation(
      id: const Uuid().v4(),
      table: table,
      pkCol: pkCol,
      tipo: TipoMutazione.update,
      payload: values,
      createdAt: DateTime.now(),
      rigaPk: id,
    );
  }

  /// Eliminazione di una singola riga.
  factory Mutation.delete(String table, String pkCol, String id) {
    return Mutation(
      id: const Uuid().v4(),
      table: table,
      pkCol: pkCol,
      tipo: TipoMutazione.delete,
      payload: const {},
      createdAt: DateTime.now(),
      rigaPk: id,
    );
  }

  /// Eliminazione di tutte le righe che soddisfano `col == value`.
  factory Mutation.deleteWhere(
    String table,
    String pkCol,
    String col,
    Object value,
  ) {
    return Mutation(
      id: const Uuid().v4(),
      table: table,
      pkCol: pkCol,
      tipo: TipoMutazione.deleteWhere,
      payload: const {},
      createdAt: DateTime.now(),
      filtroCol: col,
      filtroVal: value.toString(),
    );
  }
}