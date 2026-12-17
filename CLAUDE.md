# CLAUDE.md

## Come usare questo file e `docs/`

Questo file è la **costituzione** del progetto: regole sempre valide, comandi, identità. Il
dettaglio (perché, come, numeri, schema) sta in `docs/`. Una sola casa per ogni fatto: se un
dettaglio è nel documento, qui c'è solo il rimando — **non duplicarlo**.

`CLAUDE.md` viene caricato automaticamente a ogni sessione; i file in `docs/` **no**. Per questo
la tabella qui sotto è il meccanismo che li rende vivi: non è decorativa, va usata.

| File | Leggere quando il task tocca… | Aggiornare quando… |
|---|---|---|
| [`docs/PRODUCT.md`](docs/PRODUCT.md) | comportamento, schermate, flussi, stati, numeri di Storico/Report, accesso, catalogo | cambia **cosa fa** l'app o come si comporta per l'utente |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | layer dati, store, sync, offline, scheduler, provider, cancellazioni | cambia struttura, invarianti, flusso dei dati, regole Riverpod |
| [`docs/DATABASE.md`](docs/DATABASE.md) | tabelle, colonne, relazioni, RLS, realtime, script SQL | cambia schema, FK, policy, publication o un script di migrazione |
| [`docs/DESIGN_SYSTEM.md`](docs/DESIGN_SYSTEM.md) | colori, marchio, icone, tipografia, layout, componenti | cambia aspetto, convenzione visiva o testo di intestazione |
| [`docs/ROADMAP.md`](docs/ROADMAP.md) | si inizia o si valuta una funzionalità, o ci si chiede "si può fare X?" | una funzionalità è finita, rinviata o **scartata** (con il motivo) |
| [`docs/TESTING.md`](docs/TESTING.md) | si modifica un comportamento protetto da test | nasce/cambia un test o la mappa delle regressioni |
| [`docs/DEPLOY.md`](docs/DEPLOY.md) | build, deploy web, PWA, Firebase Hosting, piattaforme | cambia build, deploy, hosting o configurazione PWA |

Regole d'uso:

1. **All'inizio del task**, se rientra in una riga della tabella, leggi quel file prima di
   progettare o modificare. Non ricostruire le decisioni a memoria.
2. **Prima di chiudere**, aggiorna il file corrispondente **nello stesso commit** della modifica.
   Se la modifica cambia un comportamento, la documentazione non aggiornata significa lavoro non
   finito.
3. Se `CLAUDE.md` e un documento si contraddicono: per le **regole** vale `CLAUDE.md`; il
   documento va corretto. Se il documento descrive una cosa che non esiste più, correggilo o
   eliminalo.
4. `docs/archive/` è storico: non usarlo per dedurre architettura, schema o comportamento.

## Nota sul progetto

`informatoreMS20` è un duplicato di `informatoreMS` (snapshot `88d7e7c`) per proseguire lo
sviluppo su un repository autonomo. Il backend è **Supabase** (PostgREST + Auth + Realtime); la
migrazione da Firebase è conclusa lato app. **Mai committare credenziali**: `env.json`,
`scripts/supabase/.env`, service account o chiavi `service_role`.

**Nome e identità**: l'app si chiama **AQUAVIS** ovunque sia visibile all'utente — titolo di
finestra/scheda, label Android/iOS/Windows/macOS/Linux, `web/manifest.json`,
`apple-mobile-web-app-title`, `MaterialApp.title`, `AppConstants.appName`. Il **nome del
pacchetto** resta `informatoreMS20` e l'`applicationId` resta
`com.informatorems.informatoreMS`: cambiarli romperebbe l'identità dell'app e gli aggiornamenti
sopra quella già distribuita. Un rebrand dell'identità è un'operazione a parte, da pianificare.

Marchio, SVG, icone e colori: [`docs/DESIGN_SYSTEM.md`](docs/DESIGN_SYSTEM.md).

## Avvio, build, deploy

La chiave pubblica Supabase sta in `env.json` (ignorato da git, copiato da `env.example.json`) e
si passa con `--dart-define-from-file`, sia per `run` sia per le build:

```powershell
Copy-Item env.example.json env.json   # la prima volta, poi incolla la chiave
.\run.ps1                             # dispositivo predefinito ( -d chrome / -d windows )
.\build-apk.ps1                       # APK release universale ( -Split / -Bundle )
.\deploy-web.ps1                      # build release + deploy su Firebase Hosting
flutter build web --dart-define-from-file=env.json
```

- Il deploy passa sempre `--project` da `.firebaserc`: la CLI Firebase ha un progetto attivo
  globale che ha la precedenza. **Non** lanciare `firebase init hosting` (sovrascrive
  `firebase.json`).
- Non toccare le regole di cache `no-cache` di `firebase.json`; non reintrodurre il service
  worker (provato e annullato). Storia e trappole: [`docs/DEPLOY.md`](docs/DEPLOY.md).
- La chiave Supabase è compilata in `main.dart.js` ed è pubblica per design: la sicurezza sta
  nelle policy RLS.

## Accesso — password del giorno

La login chiede una password calcolata dalla data di oggi, non memorizzata:

```
<giorno-settimana>@<mese>@<anno>!
```

tre lettere minuscole per giorno e mese. Esempio: venerdì 4 dicembre 2026 → `ven@dic@2026!`.
Il confronto ignora spazi ai bordi e maiuscole (`lib/core/auth/password_giornaliera.dart`). La
regola **non va mostrata nell'app**.

Superato il controllo, il backend usa il login **anonimo** Supabase. La password decide chi
apre l'app, **non** cosa si può fare sui dati (quello resta nelle RLS). È un filtro, non una
protezione: non "irrobustirla" senza chiedere. Vedi
[`docs/PRODUCT.md`](docs/PRODUCT.md) e la richiesta aperta in
[`docs/ROADMAP.md`](docs/ROADMAP.md).

## Regole non negoziabili

Dettaglio e motivazioni in [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

1. **Layer dati**: `cache` = ultima istantanea del server; `mutazioni` = solo operazioni non
   inviate, in ordine `seq`; vista = (server o cache) **+ coda**; una scrittura va **sempre**
   prima su disco e poi inviata; la cache si usa **solo** per `NetworkFailure` (un errore di
   permessi/schema risale sempre).
2. **Proposti**: non sono in tabella, hanno id effimero, `esisteSuServer == false`. **Mai una
   `update` su un id non verificato**: in PostgreSQL un UPDATE a vuoto non è un errore e la
   modifica sparisce in silenzio. Controllare prima se la riga esiste e scegliere `update` o
   `save`/upsert. Cancellare un proposto non tocca il server; per toglierlo davvero lo si salva
   `annullato`.
3. **Cancellazioni**: le FK sono `ON DELETE RESTRICT`, quindi il database **rifiuta** un padre
   con figli. L'app tenta la sola delete e mostra l'errore: niente cascate scritte nell'app.
   **Ogni eliminazione chiede conferma**, incluso lo swipe; lo swipe esiste solo per le righe
   con `esisteSuServer == true`.
4. **Medici**: il "Salva" è l'**unico** punto che scrive (fasce incluse, cancellazioni comprese).
   Il cestino sta in AppBar e chiede conferma; il `PopScope` avvisa delle modifiche non salvate.
   Disattivare una fascia (`isFittizia`) ≠ cancellarla; disattivare un medico (`disattivato`) ≠
   disattivare una fascia. I dettagli in `PRODUCT.md`/`DATABASE.md`.
5. **Filtri**: Pianifica, Gestisci e Storico hanno **provider separati**. Non unificarli: una
   scelta in Pianifica svuoterebbe Gestisci. In Pianifica i filtri limitano medici **e singola
   fascia** (la vista non riapplica Distretto/Zona/Area); i concordati di medici esclusi restano
   visibili. Lo Stato dello Storico è una lista bianca, default `{fatto, annullato}`.
6. **Riverpod**: `invalidate` non svuota un provider (espone il valore vecchio finché il refetch
   non finisce). Le schermate che copiano un provider in stato locale devono allinearsi a ogni
   consegna nuova, non sovrascrivere modifiche non salvate, e chi salva deve `await .future`
   prima di chiudere. Riferimento: `MedicoEditScreen._fasce`.
7. **Errori**: ogni schermata che scrive gestisce `DataException`; `synced == false` = "in
   coda", non errore; `RejectedWriteException` = rifiuto del server da mostrare in rosso.
8. **Catalogo fuori dal layer generale**: `categorie`, `prodotti`, `attributi`, `varianti` **non**
   sono in `tableSpecs`; usano store dedicati `autoDispose`. Realtime, sync manuale e
   `invalidateTables` non le toccano.
9. **Non reintrodurre**: service worker proprio, export medici/fasce nell'app (è lo script
   Python), `fl_chart`, `build_runner`/`freezed`, cancellazioni a cascata, cambio di
   `applicationId`. Motivi in [`docs/ROADMAP.md`](docs/ROADMAP.md).
10. **UI**: intestazioni con `TitoloPagina` (17 px + `FittedBox`), mai il `titleLarge` a 22 px.
    App in italiano, settimana da lunedì, mai `DateFormat` di `intl` dentro `TableCalendar`.
    Su web l'app è centrata con `maxWidth: 960` (un massimo, non una larghezza fissa).
11. **Stamp di versione**: a ogni modifica al programma aggiornare la costante
    `versioneApp = '2.0.mmgghhmm'` in `lib/presentation/screens/home_screen.dart` con mese,
    giorno, ora e minuti del momento (es. `2.0.12061146` = 6 dicembre 2026, 11:46). Vale anche
    se la modifica non tocca la Home.

## Comandi di sviluppo

```bash
flutter analyze
flutter test --no-pub
flutter test --no-pub test/presentation/storico_full_screen_test.dart
flutter test --no-pub --name "nome del test"
flutter build web --dart-define-from-file=env.json   # verifica che sqflite/ffi non entrino
```

La mappa dei test (cosa protegge ciascun file) è in [`docs/TESTING.md`](docs/TESTING.md). Una
modifica che rompe un test protetto non si "sistema" cambiando il test senza aggiornare la
specifica e la documentazione.
