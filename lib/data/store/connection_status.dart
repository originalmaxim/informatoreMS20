import 'package:flutter/foundation.dart';

/// Stato di connessione e della coda, osservabile dalla UI.
///
/// I conteggi li aggiorna sempre chi conosce i nuovi valori (il sync alla fine
/// di ogni ciclo, `TableStore.write()` dopo il tentativo immediato): il widget
/// non interroga mai il database.
class ConnectionStatus extends ChangeNotifier {
  bool _offline = false;
  final Set<String> _tablesFromCache = <String>{};
  int _pending = 0;
  int _failed = 0;

  bool get offline => _offline;
  bool get usingCache => _tablesFromCache.isNotEmpty;
  List<String> get tablesFromCache => List.unmodifiable(_tablesFromCache);
  int get pendingCount => _pending;
  int get failedCount => _failed;

  void setOffline(bool value) {
    if (_offline == value) return;
    _offline = value;
    notifyListeners();
  }

  void setTableFromCache(String table, bool fromCache) {
    final changed =
        fromCache ? _tablesFromCache.add(table) : _tablesFromCache.remove(table);
    if (changed) notifyListeners();
  }

  void setQueueCounts(int pending, int failed) {
    if (_pending == pending && _failed == failed) return;
    _pending = pending;
    _failed = failed;
    notifyListeners();
  }
}