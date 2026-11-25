import 'package:informatoreMS20/data/local/local_store.dart';

/// Variante web: nessuna persistenza locale.
LocalStore createPlatformStore() => EphemeralStore();