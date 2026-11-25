import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/data/store/table_store.dart';

/// Aggiornamenti in tempo reale quando la linea c'è.
///
/// `postgres_changes` consegna insert/update/delete; l'evento NON viene
/// applicato alla riga locale (sarebbe una seconda logica di merge da
/// mantenere): si fa un refetch verificato della tabella con un debounce.
class RealtimeSync {
  RealtimeSync({
    required List<String> tables,
    required Map<String, TableStore> stores,
    required void Function(Set<String> tabelle) onTablesChanged,
    this.debounce = const Duration(milliseconds: 400),
  })  : _tables = tables,
        _stores = stores,
        _onTablesChanged = onTablesChanged;

  final List<String> _tables;
  final Map<String, TableStore> _stores;
  final void Function(Set<String> tabelle) _onTablesChanged;
  final Duration debounce;

  final List<RealtimeChannel> _channels = [];
  final Map<String, Timer> _timers = {};

  void start() {
    for (final table in _tables) {
      final channel = Supabase.instance.client
          .channel('realtime:$table')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            callback: (_) => _scheduleRefresh(table),
          )
          .subscribe();
      _channels.add(channel);
    }
  }

  void _scheduleRefresh(String table) {
    final store = _stores[table];
    if (store == null) return;
    _timers[table]?.cancel();
    _timers[table] = Timer(debounce, () async {
      try {
        await store.getAllRows(); // verifica + aggiorna istantanea
        _onTablesChanged({table});
      } on NetworkFailure {
        // caduta di rete durante il refetch: la cache resta valida
      } on DataException {
        // errore non di rete: la vista si riallineerà al prossimo accesso
      }
    });
  }

  Future<void> stop() async {
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    for (final c in _channels) {
      await c.unsubscribe();
    }
    _channels.clear();
  }
}