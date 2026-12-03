# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Nota sul progetto

Progetto `informatoreMS20`, duplicato da `informatoreMS` (snapshot `88d7e7c`). Il backend è
**Supabase** (PostgREST + Auth + Realtime); la migrazione da Firebase è completata lato app.
Non committare credenziali (`scripts/serviceAccountKey.json`, `scripts/supabase/.env`).

## Avvio

L'**URL del progetto è fisso** in `lib/core/config/supabase_config.dart`
(`https://mdlqizmhjwayqqceydmh.supabase.co`, senza `/rest/v1`: lo aggiunge il client).
La **chiave pubblica** non è nel repo: sta in `env.json` (ignorato da git), copiato da
`env.example.json`. Si passa con `--dart-define-from-file`, che vale per `run` e per le build
(i valori restano incorporati nel compilato).

```powershell
# la prima volta
Copy-Item env.example.json env.json   # poi incolla la chiave in env.json

# avvio (nessuna chiave digitata)
.\run.ps1                # dispositivo predefinito
.\run.ps1 -d chrome      # web
.\run.ps1 -d windows     # desktop

# build compilata con la stessa configurazione
.\build-apk.ps1              # APK release universale
.\build-apk.ps1 -Split       # un APK per architettura (più leggeri)
.\build-apk.ps1 -Bundle      # .aab per il Play Store
flutter build web --dart-define-from-file=env.json
```

In VS Code: *Run and Debug* → “Windows (Supabase)” / “Chrome (Supabase)”
(`.vscode/launch.json` già configurato).

La chiave pubblica (`anon` legacy oppure la nuova `sb_publishable_…`) è pubblica per design: la
sicurezza sta nelle policy RLS. Mai nell'app la password del database o la `service_role`.

## Architecture

App Flutter per calendario medico con Riverpod state management. Struttura a layer:

- **core/models** - Modelli dati (Medico, CalendarioAppuntamento, Zona, FasciaOraria)
- **data/remote** - `paged_fetch.dart` (lettura paginata con verifica dei conteggi),
  `data_errors.dart` (eccezioni tipizzate e `classifyError`)
- **data/local** - `sqlite_store.dart` (cache di lettura + coda mutazioni), `mutation.dart`,
  factory di piattaforma (web = `EphemeralStore`)
- **data/store** - `table_store.dart` (per tabella: letture verificate, cache, coda),
  `row_view.dart` (`applyMutations`: vista = istantanea + coda), `connection_status.dart`,
  `data_layer.dart` (store per tabella + sync unico)
- **data/sync** - `mutation_sync_service.dart` (flush FIFO rientrante), `realtime_sync.dart`
- **data/repositories** - contratti + implementazioni `supabase_*.dart` (solo JSON ↔ modello)
- **domain/scheduler** - Generazione automatica appuntamenti basata su periodicità
- **presentation/providers** - Provider Riverpod per state management
- **presentation/screens** - Schermate UI

## Key Patterns

**StatoCalendario**: proposto → confermato → concordato → fatto/annullato
- Proposto: generato dallo scheduler (periodicità del medico), non ancora confermato
- Confermato: confermato dall'utente ma non collegato all'anagrafata
- Concordato: collegato all'anagrafica medico tramite `calendarioAppuntamentoId`

**Layer dati (invarianti)**:
1. `cache` contiene solo l'ultima istantanea del server (semplice e verificata).
2. `mutazioni` contiene solo operazioni non ancora inviate, in ordine `seq`.
3. La vista dell'app = (server o cache) **+ coda applicata sopra**.
4. Una scrittura accoda SEMPRE prima su disco, poi tenta l'invio (`TableStore.write`).
5. Cache usata SOLO per `NetworkFailure`; un errore di permessi/schema risale sempre.

**Cancellazioni e integrità**:
- Le foreign key del database sono `ON DELETE RESTRICT`: cancellare un padre con
  figli è **rifiutato dal database**, non gestito dall'app. L'app tenta la sola
  delete dell'oggetto e mostra l'errore se il vincolo la blocca. Non esistono
  cancellazioni a cascata scritte nell'app.
- Eliminare un medico richiede quindi che prima non esistano suoi appuntamenti
  né sue fasce. Eliminare una fascia richiede che nessun appuntamento la usi.
- "Disattivare" una fascia **non** è una cancellazione: imposta `isFittizia`
  (campo `Disattivata` nell'editor). La fascia resta in tabella, esce dallo
  scheduler, e gli appuntamenti storici che la referenziano continuano a
  risolvere struttura/indirizzo.

**Riverpod Providers**:
- I repository sono costruiti su un `TableStore` preso da `tableStoreProvider('nomeTabella')`.
- I `FutureProvider` osservano `datiVersionProvider`: viene incrementato dal sync dopo un flush
  riuscito (rete di sicurezza, evita di dimenticare l'invalidazione di una dipendenza).
- `calendarioProvider` è un FutureProvider che richiede `ref.watch(refreshTriggerProvider)` per
  forzare il refresh dopo operazioni di salvataggio.
- `salva*Provider` restituiscono `WriteResult`: `synced == false` significa "in coda", non errore.
  La UI mostra "in attesa di connessione" in quel caso; `RejectedWriteException` = rifiuto del
  server da mostrare in rosso.
- Le schermate che scrivono DEVONO gestire `DataException` (nessun "Salvataggio completato"
  silenzioso).

## Development Commands

```bash
# Build and run (configurazione da env.json, vedi sopra)
.\run.ps1

# Analyze (lint)
flutter analyze

# Run tests
flutter test

# Run single test
flutter test --name "test_name"

# Build web (verifica che sqflite/ffi non entrino nella build)
flutter build web
```

Test: `test/data/paged_fetch_test.dart`, `test/data/apply_mutations_test.dart`,
`test/data/sqlite_store_test.dart`, `test/data/mutation_sync_test.dart`,
`test/domain/scheduler_fascia_test.dart` (regressione: fascia scelta per lo slot),
`test/presentation/triple_filter_row_test.dart` (regressione: il dialog dei filtri
non deve restare in caricamento se i dati arrivano dopo il tap),
`test/presentation/appuntamenti_concordati_card_test.dart` (regressione: la card
di Gestisci resta compatta e senza overflow),
`test/presentation/prossimi_appuntamenti_gruppi_test.dart` (regressione: i
"Saltati" stanno sotto una sola intestazione, i futuri per giorno).

Smoke test end-to-end contro il backend reale (login anonimo, HomeScreen, Pianifica;
non scrive dati). Solo desktop/mobile: `integration_test` non supporta il web.

```powershell
flutter test integration_test\app_smoke_test.dart -d windows --dart-define-from-file=env.json
```