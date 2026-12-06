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

# build web + deploy su Firebase Hosting (progetto da .firebaserc)
.\deploy-web.ps1                     # compila in release e pubblica
.\deploy-web.ps1 -Message "..."      # con un messaggio di release
.\deploy-web.ps1 -SkipBuild          # pubblica il build/web esistente
```

Il deploy passa sempre `--project` (letto da `.firebaserc`): la CLI Firebase tiene
il progetto attivo in una config globale che ha la precedenza su `.firebaserc`,
quindi senza il flag si rischia di pubblicare su un altro progetto. Non lanciare
`firebase init hosting`: sovrascrive `firebase.json` e azzera le regole di cache.

### Web app installabile (Android/Chrome e iPhone)

Non c'è niente da configurare perché Chrome offra "Installa": lo fa già. E non è
il service worker a deciderlo — Flutter dal 3.22 genera uno stub deprecato che si
autodisinstalla, e va **lasciato com'è**. Un worker proprio è stato provato e poi
**annullato**: partiva dalla diagnosi sbagliata che Chrome pretendesse un gestore
`fetch`, mentre sul sito le due voci ("Installa" e "Crea scorciatoia") comparivano
già. Se un domani "Installa" non comparisse più, la diagnosi da rifare è quella,
non questa.

Nel menu di Chrome le due voci fanno cose diverse, ed è l'unica scelta che conta:

- **Installa** → una WebAPK: appare fra le app, apre **senza barra degli indirizzi**,
  e si aggiorna da sola a ogni deploy (icona e nome compresi).
- **Crea scorciatoia** → un segnalibro: apre con la barra, come una pagina web, e
  icona/nome restano quelli del momento in cui è stato creato. Per cambiarla va
  cancellata e rifatta.

### Web app su iPhone (a tutto schermo)

Aprire l'URL in Safari **non** può andare a tutto schermo: iOS non permette a una
pagina web di nascondere la barra di Safari. Il "tutto schermo" si ottiene solo
con **Condividi → Aggiungi a Home**: la voce diventa una web app che si apre
senza barra, come un'app. Perché funzioni:

- `web/index.html` → `apple-mobile-web-app-capable` (e `mobile-web-app-capable`),
  `apple-mobile-web-app-status-bar-style: default`, `viewport-fit=cover`
  (necessario perché Flutter riceva le zone sicure del notch come padding di
  `MediaQuery`), `user-scalable=no` (niente zoom da pinch/doppio tap).
- `web/manifest.json` → `display: standalone` (Android/Chrome).
- I colori in `index.html`, `manifest.json` e in `firebase.json` (`theme-color`,
  sfondo `#F4FBF9`, primario `#006A65`) devono restare allineati al `seedColor`
  del tema in `lib/main.dart`: se cambia quello, cambiano tutti.
- **NON** usare `apple-mobile-web-app-status-bar-style: black-translucent`: il
  contenuto finirebbe sotto la barra, ma il testo della barra resterebbe bianco e
  sarebbe invisibile sull'AppBar chiara.
- `manifest.json` e `favicon.png` sono `no-cache` in `firebase.json`: senza,
  dopo un deploy il nome/copie resterebbero quelli vecchi (iOS li prende dalla
  cache al momento dell'aggiunta a Home, quindi **va rimossa e riaggiunta** per
  rivedere nome e icona).

In VS Code: *Run and Debug* → “Windows (Supabase)” / “Chrome (Supabase)”
(`.vscode/launch.json` già configurato).

La chiave pubblica (`anon` legacy oppure la nuova `sb_publishable_…`) è pubblica per design: la
sicurezza sta nelle policy RLS. Mai nell'app la password del database o la `service_role`.

## Accesso all'app — password del giorno

La schermata di login chiede una **password calcolata dalla data di oggi** e non memorizzata da
nessuna parte (`lib/core/auth/password_giornaliera.dart`):

```
<giorno-settimana>@<mese>@<anno>!
```

tre lettere minuscole per giorno della settimana e mese. Es. **venerdì 4 dicembre 2026 →
`ven@dic@2026!`**. Il confronto ignora spazi ai bordi e maiuscole. La regola **non va mostrata
nell'app** (campo "Password" e basta): chi ha il file compilato la può comunque leggere.

Superato il controllo l'accesso al backend resta quello di sempre (login **anonimo** Supabase):
questa password decide chi apre l'app, **non** cosa si può fare sui dati — quello resta nelle
policy RLS, che non cambiano. È un filtro, non una protezione dei dati.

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
- **`calendario_appuntamenti.annotazioni` è dell'appuntamento, non del medico.**
  `Medico.annotazioni` resta l'anagrafica del medico. La colonna è nuova: sui
  database già creati va aggiunta con `scripts/supabase/add_annotazioni.sql`
  (o con `create_tables.py`, che fa lo stesso `add column if not exists`); senza
  il **reload dello schema PostgREST** l'upsert della colonna viene rifiutato
  con "column ... does not exist".
- **I `proposti` NON sono in tabella**: lo scheduler li genera in memoria ad
  ogni `calendarioProvider` e `CalendarioAppuntamento.esisteSuServer` è false.
  Il loro `id` è un uuid effimero, rigenerato la volta dopo. Da qui due
  conseguenze da non dimenticare:
  - **MAI una `update` su un id non verificato**: in PostgreSQL un UPDATE che non
    trova righe non è un errore, quindi la scrittura "riesce" e la modifica
    sparisce in silenzio. `salvaAppuntamentoProvider` controlla prima se la riga
    esiste e sceglie `update` o `save` (upsert); `CalendarioRepository` espone
    entrambi.
  - **Cancellare un proposto non tocca il server** (`SupabaseCalendarioRepository.delete`
    non accoda nulla se l'id non è in tabella) e non è permanente: al massimo
    ricompare alla prossima generazione. Per toglierlo davvero si salva come
    `annullato` (priorità più alta del proposto nell'unione finale).
- **Ogni eliminazione chiede conferma**, sempre, incluso lo swipe: il widget
  `AppuntamentoRigaCompatta` ha `onDismiss` di tipo `Future<bool> Function()` e
  anima via la card **solo** se il chiamante conferma. Lo swipe è offerto solo
  dove `esisteSuServer` è true (i proposti non hanno nulla da cancellare).

**Riverpod Providers**:
- I repository sono costruiti su un `TableStore` preso da `tableStoreProvider('nomeTabella')`.
- I `FutureProvider` osservano `datiVersionProvider`: viene incrementato dal sync dopo un flush
  riuscito (rete di sicurezza, evita di dimenticare l'invalidazione di una dipendenza).
- **Lingua e settimana**: `MaterialApp` è in italiano (`flutter_localizations`, `Locale('it','IT')`):
  date picker, time picker, "Annulla" e mesi/giorni del `TableCalendar` sono in italiano. La settimana
  del calendario va **da lunedì a domenica** (`startingDayOfWeek: StartingDayOfWeek.monday` nel
  `TableCalendar`: il default della libreria è domenica). La riga dei nomi è scritta in app
  (`dowTextFormatter`, lettere `L M M G V S D`) e il titolo del mese (`titleTextFormatter`,
  "dicembre 2026") sono scritti in app, **non** via `intl`: `TableCalendar` chiama `DateFormat` con
  la propria locale e senza dati caricati lancia `LocaleDataException`; passare solo
  `locale: 'it_IT'` non traduce nulla e in test fa saltare il calendario.
  `ripartizioneSettimanaleProvider` (il "5+5+5+4+1" sotto
  il Calendario) conta negli stessi blocchi: la prima settimana parte dal lunedì precedente al primo
  del mese, e i giorni in coda cadono nel mese dopo. Non tornare a "blocchi di 7 giorni dal giorno 1":
  non coincidevano con le righe disegnate sotto il riepilogo.
- I provider `distrettoProvider`, `zoneProvider` e `areaProvider` **riordinano in ordine alfabetico**
  (`etichetta`/`nome`, maiuscole ignorate) dopo la lettura. I repository ordinano per chiave —
  distretti per `codice`, aree per `id` `A001`… — che è l'ordine di inserimento, non quello che uno
  cerca. L'ordinamento sta nei provider e non nei repository, così vale allo stesso modo per
  l'anagrafica medico, le schermate da menu e i filtri di Pianifica, e `distrettiByAslProvider`
  (unico chiamante che ha bisogno del codice) resta libero di decidere.
- **Filtri di Pianifica e generazione**: in Pianifica i filtri Distretto/Zone/Aree vivono nei provider
  **propri** (`distrettiPianificaProvider`, `zonePianificaProvider`, `areePianificaProvider` in
  `filtri_pianifica_provider.dart`) e `calendarioProvider` li usa per limitare i medici passati allo
  scheduler (`passaFiltriMedico`, riferimento = fascia principale nr=0). Cambiare filtro **rigenera**:
  i posti di `maxMediciPerGiorno` si distribuiscono solo tra i medici che passano. Gestisci e Medici
  usano i provider condivisi (`distrettiSelezionatiProvider`, ecc.): **non unificarli di nuovo**,
  altrimenti una scelta fatta in Pianifica svuoterebbe Gestisci. In Pianifica la vista NON riapplica
  Distretto/Zona/Area (lo ha già fatto lo scheduler): i concordati di medici esclusi sono righe in
  tabella e vanno sempre mostrati. Il filtro Stato resta di vista. `TripleFilterRow(provider:)`
  sceglie il gruppo; il default sono i provider condivisi.
- `calendarioProvider` è un FutureProvider che richiede `ref.watch(refreshTriggerProvider)` per
  forzare il refresh dopo operazioni di salvataggio.- `salva*Provider` restituiscono `WriteResult`: `synced == false` significa "in coda", non errore.
  La UI mostra "in attesa di connessione" in quel caso; `RejectedWriteException` = rifiuto del
  server da mostrare in rosso.
- Le schermate che scrivono DEVONO gestire `DataException` (nessun "Salvataggio completato"
  silenzioso).

## Periodi non lavorativi

Intervalli in cui **non si lavora per nessuno** (ferie, festivi, chiusure), salvati nella tabella
`periodi_non_lavorativi` (`id`, `dataInizio`, `dataFine`, `descrizione`; date `text` in formato
`YYYY-MM-DD`, estremi **inclusi**). Si gestiscono da *Home → Periodi non lavorativi*.

- Lo scheduler li salta: `CalendarScheduler.genera(giorniNonLavorativi:)` non propone nulla in quei
  giorni e **non applica la periodicità**, cioè riprova il giorno dopo — applicarla sbalzerebbe di un
  mese un medico la cui visita cade in un giorno di chiusura (stessa regola di
  `_trovaProssimoGiornoValido`).
- Il Calendario Mese li evidenzia in rosso (`giorniNonLavorativiProvider`) e la finestra di dettaglio
  avverte, **senza bloccare**, se la data scelta cade in un periodo di stop: una visita
  straordinaria in quel giorno deve comunque poter essere salvata.
- Gli appuntamenti **già in tabella** nei giorni di stop restano dove sono: i periodi agiscono
  solo sulla generazione delle proposte, non cancellano nulla.
- Su un database già creato la tabella va aggiunta con `scripts/supabase/add_periodi_non_lavorativi.sql`
  (o con `create_tables.py`, che fa lo stesso) — e va aggiunta anche alla publication
  `supabase_realtime`, altrimenti il realtime non riceve gli eventi.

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

Test: `test/presentation/filtri_pianifica_generazione_test.dart` (regressione: i filtri di Pianifica
limitano i medici passati allo scheduler; i concordati restano),
`test/presentation/filtri_pianifica_gruppo_test.dart` (regressione: i filtri di Pianifica non toccano
Gestisci), `test/presentation/ordinamento_alfabetico_test.dart` (regressione: distretti, zone e aree in
ordine alfabetico, e il prossimo codice area resta il massimo numerico),
`test/domain/scheduler_periodi_non_lavorativi_test.dart` (regressione: nei giorni di stop lo
scheduler non propone nulla e non sposta la periodicità), `test/presentation/periodi_non_lavorativi_test.dart`
(regressione: elenco e editor dei periodi), `test/data/paged_fetch_test.dart`, `test/data/apply_mutations_test.dart`,
`test/data/sqlite_store_test.dart`, `test/data/mutation_sync_test.dart`,
`test/domain/scheduler_fascia_test.dart` (regressione: fascia scelta per lo slot),
`test/presentation/triple_filter_row_test.dart` (regressione: il dialog dei filtri
non deve restare in caricamento se i dati arrivano dopo il tap),
`test/presentation/appuntamenti_concordati_card_test.dart` (regressione: la card
di Gestisci resta compatta e senza overflow),
`test/presentation/appuntamenti_concordati_filtri_test.dart` (regressione:
Gestisci usa gli stessi filtri di Pianifica — Distretti/Zone/Aree/Stato, dagli
stessi provider condivisi — e li applica alla lista),
`test/core/password_giornaliera_test.dart` (regressione: la password del giorno
è `ven@dic@2026!` per il 4/12/2026, e i casi che deve respingere),
`test/presentation/login_screen_test.dart` (regressione: senza la password di
oggi non parte nessuna chiamata al backend),
`test/data/calendario_delete_test.dart` (regressione: cancellare un id che non è
in tabella — un proposto — non accoda nulla),
`test/presentation/appuntamento_riga_dismiss_test.dart` (regressione: lo swipe
anima via la card solo se la conferma è positiva),
`test/presentation/prossimi_appuntamenti_gruppi_test.dart` (regressione: i
"Saltati" stanno sotto una sola intestazione, i futuri per giorno),
`test/presentation/calendario_giorno_lista_test.dart` (regressione: toccare un
giorno non apre il dialog, la lista usa la riga compatta di Gestisci e il "+"
apre il nuovo appuntamento sul giorno selezionato),
`test/presentation/appuntamento_dettaglio_test.dart` (regressione: la finestra
di dettaglio mostra fascia/medico/zona/distretto; "Annulla appuntamento" chiede
archivia o sposta, "Effettuato" chiede se prefissare; il vecchio appuntamento
cambia stato **solo** dopo che la scheda nuova è stata confermata; le
annotazioni dell'appuntamento si salvano distinte da quelle del medico).

Smoke test end-to-end contro il backend reale (login anonimo, HomeScreen, Pianifica;
non scrive dati). Solo desktop/mobile: `integration_test` non supporta il web.

```powershell
flutter test integration_test\app_smoke_test.dart -d windows --dart-define-from-file=env.json
```