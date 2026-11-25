import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/store_factory.dart';

/// Il [LocalStore] della piattaforma: SQLite su mobile/desktop, nessuna
/// persistenza su web.
final localStoreProvider = Provider<LocalStore>((ref) => createLocalStore());