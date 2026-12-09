/// Costanti dell'applicazione.
class AppConstants {
  AppConstants._();

  /// Nome commerciale dell'app. Coincide con `pubspec.yaml`/`web/manifest.json`
  /// solo per caso: il nome del pacchetto resta `informatoreMS20` (import e
  /// `applicationId` non cambiano, altrimenti gli aggiornamenti non si
  /// installerebbero sopra l'app già distribuita).
  static const String appName = 'AQUAVIS';

  // Durata di default in minuti per una visita.
  static const int defaultTempoVisitaMinuti = 30;

  // Numero massimo di appuntamenti per giorno per medico.
  static const int defaultMaxAppuntamentiGiorno = 1;
}
