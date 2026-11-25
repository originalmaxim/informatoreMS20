/// Configurazione Supabase.
///
/// L'URL del progetto è **fisso** (un solo backend per questa app).
/// La chiave pubblica arriva invece da fuori, così non va digitata a ogni
/// `flutter run`: si passa con `--dart-define-from-file=env.json` (vedi
/// `env.example.json` e `.vscode/launch.json`). In alternativa si possono
/// usare i singoli `--dart-define=SUPABASE_ANON_KEY=...`.
///
/// Attenzione all'URL: `Supabase.initialize` vuole **solo l'origine**
/// (`https://<ref>.supabase.co`). Il client aggiunge da sé `/rest/v1` alle
/// chiamate PostgREST e `/auth/v1`, `/realtime/v1` agli altri servizi: se
/// nell'URL si mette `/rest/v1`, le richieste finiscono su `/rest/v1/rest/v1`.
class SupabaseConfig {
  /// URL del progetto, senza path finale.
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://mdlqizmhjwayqqceydmh.supabase.co',
  );

  /// Chiave pubblica legacy (`anon`, un JWT che inizia con `eyJ…`).
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Chiave pubblica nuova (`sb_publishable_…`).
  static const String publishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// La chiave pubblica effettiva: la nuova forma se presente, altrimenti la
  /// legacy. Entrambe sono equivalenti davanti alle policy RLS.
  static String get apiKey =>
      publishableKey.isNotEmpty ? publishableKey : anonKey;

  static bool get isConfigured => url.isNotEmpty && apiKey.isNotEmpty;
}