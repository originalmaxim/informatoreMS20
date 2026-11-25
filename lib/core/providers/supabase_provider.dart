import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:informatoreMS20/core/config/supabase_config.dart';

/// Provider per l'inizializzazione Supabase.
final supabaseInitializationProvider = FutureProvider<void>((ref) async {
  if (!SupabaseConfig.isConfigured) {
    throw Exception(
      'Supabase non configurato: mancano SUPABASE_URL e la chiave pubblica. '
      'Avviare con --dart-define=SUPABASE_URL=... e '
      '--dart-define=SUPABASE_ANON_KEY=... (oppure SUPABASE_PUBLISHABLE_KEY).',
    );
  }
  // `Supabase.initialize` è idempotente: se già inizializzato non fa nulla.
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.apiKey,
  );
});