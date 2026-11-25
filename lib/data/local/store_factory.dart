import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/store_factory_stub.dart'
    if (dart.library.io) 'package:informatoreMS20/data/local/store_factory_io.dart'
    as platform;

/// Crea il [LocalStore] adatto alla piattaforma corrente.
///
/// - web → [EphemeralStore] (nessuna persistenza);
/// - mobile/desktop → [SqliteStore].
LocalStore createLocalStore() => platform.createPlatformStore();