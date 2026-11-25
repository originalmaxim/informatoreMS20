import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/sqlite_store.dart';

/// Variante mobile/desktop: SQLite su disco.
LocalStore createPlatformStore() {
  final isFfi = defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;
  if (isFfi) {
    sqfliteFfiInit();
    final ffiFactory = databaseFactoryFfi;
    sqflite.databaseFactory = ffiFactory;
    // Percorso esplicito e stabile su desktop. Senza questo, sqflite_common_ffi
    // usa <cwd>/.dart_tool/sqflite_common_ffi/databases, quindi cache e coda
    // cambierebbero posizione al variare della directory di avvio.
    // `SqliteStore` crea la cartella se manca.
    return SqliteStore(
      factory: ffiFactory,
      path: p.join(_desktopDataDir(), 'informatoreMS20', 'informatore_dati.db'),
    );
  }
  // Su Android/iOS/macOS il default di sqflite è già la cartella dati dell'app.
  return SqliteStore(factory: sqflite.databaseFactory);
}

/// Cartella dati utente su Windows/Linux.
String _desktopDataDir() {
  final env = Platform.environment;
  if (Platform.isWindows) {
    final appData = env['APPDATA'];
    if (appData != null && appData.isNotEmpty) return appData;
  } else {
    final xdg = env['XDG_DATA_HOME'];
    if (xdg != null && xdg.isNotEmpty) return xdg;
    final home = env['HOME'];
    if (home != null && home.isNotEmpty) return p.join(home, '.local', 'share');
  }
  // Ripiego: directory corrente. Meglio un percorso prevedibile che un crash.
  return Directory.current.path;
}