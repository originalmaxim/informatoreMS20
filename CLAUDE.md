# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Nota sul progetto

Progetto `informatoreMS20`, duplicato da `informatoreMS` (snapshot `88d7e7c`). Il backend è
**Supabase** (PostgREST + Auth + Realtime); la migrazione da Firebase è completata lato app.
Non committare credenziali (`scripts/serviceAccountKey.json`, `scripts/supabase/.env`).

**Nome e identità**: l'app si chiama **AQUAVIS** ovunque sia visibile all'utente — titolo della
finestra/scheda, label Android/iOS/Windows/macOS/Linux, `web/manifest.json`,
`apple-mobile-web-app-title`, `MaterialApp.title` e `AppConstants.appName`. Il **nome del pacchetto**
resta `informatoreMS20` e l'`applicationId` resta `com.informatorems.informatoreMS`: cambiarli
cambierebbe l'identità dell'app e gli aggiornamenti non si installerebbero sopra quella già
distribuita. Se un giorno serve un rebrand anche dell'identità, è un'operazione a parte (e va
pianificata con chi ha l'app installata).

Marchio e icone:
- `assets/logo/aquavis.svg` — logo completo (riga "AQUAVIS" + gocce + sottotitolo
  "DERMOIDRACEUTICA"): è quello mostrato in Home e nella login, tramite il widget
  `MarchioCompleto` in `home_screen.dart`. La **AppBar della Home non ha titolo**:
  il marchio sta solo nell'intestazione della dashboard, ripeterlo era ridondante.
- `assets/logo/aquavis_titolo.svg` — solo la riga "AQUAVIS" (lettere + gocce), usata nel drawer.
- `assets/logo/aquavis_gocce.svg` — solo le gocce, per il cerchio del drawer.
  Si colorano con `colorFilter` di `flutter_svg` (`BlendMode.srcIn`).
- `assets/icon/app_icon_1024.png` — icona sorgente 1024×1024 (gocce bianche su blu `#4FAED1`),
  generata dal logo SVG. Da qui si rigenerano tutte le icone di piattaforma: `web/icons/*`,
  `web/favicon.png`, `android/.../mipmap-*/ic_launcher*.png`, `ios/.../AppIcon.appiconset`,
  `macos/.../AppIcon.appiconset`, `windows/runner/resources/app_icon.ico`.
  Il PNG fornito in origine era 43×42: troppo piccolo per un'icona, per questo la sorgente è
  stata renderizzata dal vettoriale con il tratto ispessito (a 48px il tratto originale spariva).
- Android ha un'**icona adattiva** (`mipmap-anydpi-v26/ic_launcher.xml`): sfondo blu da
  `values/colors.xml`, gocce bianche in `ic_launcher_foreground.png` (marchio al 55% del canvas,
  dentro la safe zone di qualunque maschera). La label è `@string/app_name` in `values/strings.xml`.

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

### Larghezza dell'app su web

In `lib/main.dart` il `builder` di `MaterialApp` centra l'app in una colonna da
**960 px** (`ConstrainedBox(maxWidth: 960)`), solo su web. È un `maxWidth`, non
una larghezza fissa: su un telefono o su una finestra più stretta il vincolo è
inerte e l'app si adatta alla larghezza reale dello schermo — nessun rilevamento
di dispositivo da mantenere. Su un monitor da 1920 la colonna lascia metà schermo
per lato, per questo è centrata su un fondo `surfaceContainerHighest`.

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
- Nome e icona in `manifest.json`/`index.html` sono **AQUAVIS**: nome e icone si
  prendono al momento dell'installazione, quindi dopo un rebrand vanno rifatti
  (su iPhone: rimuovere e riaggiungere a Home; la scorciatoia di Chrome resta
  com'era, la WebAPK "Installa" si aggiorna da sola al deploy).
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
- **Nella scheda Medici il cestino sta in app bar** (in alto a destra), non più
  sotto "Salva": chiede SEMPRE conferma. La schermata ha un `PopScope` che
  avvisa ("Modifiche non salvate") se si esce con fasce o anagrafica toccate e
  non salvate — le fasce nuove hanno id effimero e la foreign key sul medico,
  quindi non si possono scrivere prima del "Salva" finale. **Il "Salva" è
  l'unico punto che scrive**: anche la cancellazione di una fascia chiesta
  durante la sessione (`_fasceDaEliminare`) parte lì, così uscire senza salvare
  non cancella nulla.
- "Disattivare" una fascia **non** è una cancellazione: imposta `isFittizia`
  (campo `Disattivata` nell'editor). La fascia resta in tabella, esce dallo
  scheduler, e gli appuntamenti storici che la referenziano continuano a
  risolvere struttura/indirizzo.
- **`medici.disattivato` è diverso da `fasceOrarie.isFittizia`.** Il primo spegne
  l'intero medico; il secondo una singola fascia. Regole:
  - un medico **disattivato** non si propone in Pianifica e non compare tra i
    medici selezionabili in "Nuovo appuntamento" (Pianifica, Gestisci,
    Calendario). I suoi appuntamenti **già in tabella restano visibili**: si
    nasconde il medico, non la storia. `salvaAppuntamentoProvider` rifiuta un
    appuntamento *nuovo* su un medico spento, ma accetta ancora il salvataggio di
    una riga già esistente.
  - un medico **attivo con tutte le fasce disattive** non viene proposto dallo
    scheduler (nessuna fascia utilizzabile), ma resta selezionabile per un
    appuntamento manuale su quelle fasce.
  - `mediciAttiviProvider` è la lista usata da scheduler e picker; `mediciProvider`
    resta **tutti** e serve a risolvere il nome anche dei medici spenti.
  - La scheda Medici nasconde i disattivati di default; il pulsante "occhio" in
    app bar (`mostraMediciDisattivatiProvider`) li fa comparire. È l'unico posto
    dove si possono vedere e riattivare.
  - La colonna va aggiunta a un database esistente con
    `scripts/supabase/add_medici_disattivato.sql` (e col reload di PostgREST).
- **`calendario_appuntamenti.annotazioni` è dell'appuntamento, non del medico.**
  `Medico.annotazioni` resta l'anagrafica del medico. La colonna è nuova: sui
  database già creati va aggiunta con `scripts/supabase/add_annotazioni.sql`
  (o con `create_tables.py`, che fa lo stesso `add column if not exists`); senza
  il **reload dello schema PostgREST** l'upsert della colonna viene rifiutato
  con "column ... does not exist".
- **`medici.email`** è l'email del medico, facoltativa, e si inserisce **solo
  dalla scheda di modifica del medico** (unico punto in cui è mostrata:
  non compare nelle liste né nel dettaglio appuntamento). Sui database esistenti
  va aggiunta con `scripts/supabase/add_medico_email.sql` (o `create_tables.py`)
  e reload PostgREST, altrimenti l'upsert del medico viene rifiutato.
  `Medico.copyWith(email:)` usa un sentinella: passare `null` **svuota** il
  campo (il "Salva" manda null quando si cancella; per gli altri campi nulli
  vale ancora il vecchio `?? this`, che non permette di svuotare).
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
- **Intestazioni di schermata**: `TitoloPagina('<sezione>')`
  (`presentation/widgets/app_bar_titolo.dart`) scrive `AQUAVIS - <sezione>` a 17px dentro un
  `FittedBox(scaleDown)`. Il `FittedBox` serve: "Specializzazioni" o "Periodi non lavorativi" con
  due-tre icone di azione non entrano a 360px a 17px, e senza si troncherebbero. Non tornare al
  `titleLarge` di default (22px): su telefono le intestazioni non ci stanno.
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
- **Storico appuntamenti** (`storico_full_screen.dart`, dal tasto in alto a destra della card
  "appuntamenti" della Home, dall'icona `history` in fondo dopo il Calendario e dal drawer):
  è una **tabella compatta** degli appuntamenti **conclusi** (fatto/annullato) più, se accesi,
  **concordati e confermati** ancora in corso, una riga per
  appuntamento con **orario, medico e zona** e l'intestazione che cambia a ogni giorno. In alto
  ricerca libera sul medico, poi **una sola riga** con i filtri Distretto / Zona / Stato e, in
  coda, l'**intervallo date compatto** (`CompactDateRangeField`, default ultimi 30 giorni): è il
  `trailing` di `TripleFilterRow`, così non occupa una riga a parte. Lo stato è una **lista bianca
  con default `{fatto, annullato}`**, non "vuoto = nessun filtro": spegnere una spunta deve togliere
  davvero, e con tutte spente la lista è vuota. Il filtro Stato offre anche **concordato** e
  **confermato** (mai "proposto", che non esiste in tabella), **spenti di default**: si accendono a
  mano quando si vogliono rivedere gli accordi in corso. Anche per loro vale l'intervallo date. In
  fondo il totale degli **effettuati**, degli **annullati** e dei **concordati/confermati** (una
  voce sola che somma i due stati; conta i filtrati, gli stessi mostrati). Ogni riga porta **la
  stessa icona e lo stesso colore della voce di totale** (spunta verde = fatto, X rossa =
  annullato, stretta di mano turchese = concordato/confermato), così il totale fa da legenda.
  L'icona `sort` in AppBar ordina per **Data appuntamento** (default) o **Data inserimento**
  (`dataCreazione`; se manca si usa la data dell'appuntamento), **entrambi decrescenti**; con
  "inserimento" le intestazioni di giorno diventano "Inseriti oggi / Inseriti il …", perché il
  giorno mostrato è quello di registrazione, non della visita; in quel caso ogni riga mostra
  **sotto l'orario, in piccolo, la data della visita (gg/mm)**, che altrimenti sparirebbe. Toccando una riga si apre
  `mostraAppuntamentoDettaglio(..., statico: true)`: la finestra di Gestisci in **sola lettura**,
  senza "Conferma"/"Annulla appuntamento"/"Effettuato" e con data/ora/annotazioni non modificabili.
  - I filtri sono **propri** (`distrettiStoricoProvider`, `zoneStoricoProvider`, `statiStoricoProvider`
    in `filtri_storico_provider.dart`), come quelli di Pianifica: una scelta nello storico non deve
    toccare Gestisci. `FiltriProviders` ha anche un campo `stati` (default = provider condiviso)
    proprio per questo; senza, il filtro Stato dello storico finiva per svuotare Gestisci.
  - Il filtro Area non è mostrato (`mostraFiltroAree: false`): lo storico filtra solo per
    distretto e zona.
- **Export Excel medici e fasce: NON è nell'app**, è lo script Python
  `scripts/supabase/export_medici_fasce.py` (lanciato a mano, con `.env`). Il pulsante è stato
  tolto dalla scheda Medici e l'`EsportaMediciFasceUseCase` Dart è stato eliminato: non
  reintrodurlo nell'app. Il foglio ha una riga **per fascia** (anagrafica del medico ripetuta),
  colonne `Medico disattivato`/`Fascia disattivata` come `SI`/`NO`, **ID Medico** e **ID Fascia**
  in fondo (chiavi per un UPDATE), intestazione bloccata e bande alternate al cambio medico. La
  **specializzazione non è esportata**; l'ordine è: Medico, Nr. Distretto, Distretto, Zona, Area,
  Struttura, Indirizzo, Medico disattivato, Fascia nr/inizio/fine, Giorni, Fascia disattivata,
  Periodicità, Annotazioni, Telefono, Prodotti, Durata, ID Medico, ID Fascia. **Nr. Distretto**
  (`distretti.nrDistretto`) precede il nome del distretto. **Distretto e Area sono il nome
  breve** (`distretti.nome`, `aree."Nome"`), non la descrizione estesa; se il nome è vuoto si
  usa la descrizione, e i ritorni a capo nel nome diventano spazi. Un medico senza fasce ha
  comunque una riga. Lo script esporta **tutti** i medici, disattivati compresi.
- **L'export di Pianifica resta nell'app** (icona `file_download` in `ProssimiAppuntamentiScreen`,
  `EsportaAppuntamentiUseCase`). Su web il pulsante è protetto da `esportazioneInCorsoProvider`:
  senza, due tocchi ravvicinati (il pulsante restava toccabile finché il dialog non si disegnava)
  facevano partire due `FileSaver.saveFile` e quindi **due download identici**.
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
- **Filtro da una riga di Pianifica**: il pulsante filtro su ogni card (`azioneFiltro` di
  `AppuntamentoRigaCompatta`) apre "Filtra solo quelli :" con distretto/area/zona della fascia
  **dell'appuntamento toccato** (non della principale del medico: un medico può avere fasce in
  distretti diversi, e filtrare dalla card del 12 deve proporre il 12), con le spunte che partono
  **dallo stato dei filtri già attivi** (riaprendo il popup si vede cosa è in uso; "Spunta tutto"
  li accende tutti in un tocco). "Filtra" scrive negli **stessi** provider di `TripleFilterRow`
  (`*PianificaProvider`), quindi è identico ai combo in alto e rigenera lo scheduler; "Togli
  filtri" svuota i tre provider e torna alla lista non filtrata; "Indietro" non tocca nulla.
  Le anagrafiche vanno lette con `watch` dentro il dialog: al tocco possono essere ancora in
  caricamento, e i nomi risolti una volta resterebbero "Non disponibile". Il pulsante è dentro
  l'`Align` della card con `heightFactor: 1` (senza, la card si gonfia all'altezza disponibile).
  **Il filtro vale anche sulla singola fascia, non solo sul medico**: `calendarioProvider` passa
  a `CalendarScheduler.genera` il predicato `fasciaAmmessa` (`fasciaPassaFiltri`), così lo slot
  nasce solo su una fascia che rientra nel filtro — altrimenti un medico con nr=0 nel 12 e nr=1
  nel 27 comparirebbe in lista con l'indirizzo del 27 pur avendo filtrato il 12 (e la finestra di
  dettaglio mostrerebbe quella fascia). Se nessuna fascia ammessa è valida quel giorno, il medico
  non riceve proposta: meglio nessuna riga che una nella sede sbagliata.
- **Prossima e ultima visita** (`prossimeVisiteProvider`, `ultimeVisiteProvider`): la prossima è
  **solo** un concordato/confermato **futuro** (i proposti e la stima "ultimo fatto + periodicità"
  non contano: se non c'è un accordo la casella resta vuota). L'ultima è il `fatto` più recente
  **non nel futuro**. Nella lista Medici stanno sulla stessa riga in forma fissa
  `Ultima Visita : gg/mm/aaaa   Prossima : gg/mm/aaaa`, con `__/__/____` quando la data non c'è
  (vuoto = "nessuna visita", non dato mancante). La riga sopra mostra `Distr. <nome> · Zona <nome>`
  con etichette fisse: la specializzazione non è scritta in chiaro (la dice l'icona).
- `calendarioProvider` è un FutureProvider che richiede `ref.watch(refreshTriggerProvider)` per
  forzare il refresh dopo operazioni di salvataggio.- `salva*Provider` restituiscono `WriteResult`: `synced == false` significa "in coda", non errore.  La UI mostra "in attesa di connessione" in quel caso; `RejectedWriteException` = rifiuto del
  server da mostrare in rosso.
- **Riverpod: `invalidate` non svuota un provider.** Lo marca da rileggere ma continua a
  esporre il valore precedente (`AsyncLoading` con `hasValue == true`) finché la lettura non
  finisce. Da qui due regole nelle schermate che copiano un provider in stato locale
  (`MedicoEditScreen._fasce` è il caso di riferimento):
  - la lista locale va allineata **a ogni consegna nuova** (identità dell'istanza), non solo
    quando è vuota — altrimenti alla riapertura durante un refetch resta ferma sul valore
    vecchio e la modifica sembra persa finché non si salva una seconda volta;
  - una consegna del server **non** sovrascrive modifiche locali non ancora salvate
    (`_modificheLocali`), e chi salva invalida **e attende** (`await provider.future`) che il
    refetch sia concluso prima di chiudere, così chi riapre trova già il dato nuovo.
- Le schermate che scrivono DEVONO gestire `DataException` (nessun "Salvataggio completato"
  silenzioso).

## Catalogo prodotti

Il catalogo (`categorie`, `prodotti`, `attributi`, `varianti`, da
`scripts/supabase/add_catalogo_prodotti.sql` e `import_catalogo.py`) si apre da
*Home → menu → Catalogo → Prodotti* (`prodotti_screen.dart`). Nell'app è di
**sola lettura**: l'elenco è diviso per categoria (una per riga con il conteggio),
dentro ogni gruppo i prodotti sono in ordine alfabetico.

- Ogni riga ha la **foto** presa da `prodotti.urlfoto` (84×84, ritagliata; se
  l'URL manca o non carica resta un segnaposto, così le righe non saltano),
  il **nome** affiancato, sotto il prezzo e — solo se `prezzo` è diverso da
  `listini` — il **listino barrato** più piccolo. Le **varianti** possibili
  compaiono come una riga per attributo (`Formato: 200 ml`); la spunta a destra
  seleziona l'articolo. Un articolo `disponibile = false` è attenuato, non
  spuntabile e marcato "Non disponibile".
- Toccando la riga si apre `ProdottoDettaglioDialog`: foto grande intera
  (`contain`), prezzo con listino barrato, disponibilità, varianti come chip e
  la **descrizione lunga** selezionabile (i ritorni a capo sono conservati).
- Il pulsante **email** in alto a destra apre `InvioEmailProdottiDialog`
  (`invio_email_prodotti_dialog.dart`): chiede prima il **medico** (facoltativo,
  elenco da `mediciProvider`); scegliendone uno con `Medico.email` l'indirizzo
  viene proposto nel campo destinatario ed è modificabile; senza medico l'email
  si scrive a mano. "Invia" per ora non spedisce nulla: chiude il dialogo e
  mostra «Manca configurazione posta.». La spunta vive in
  `selezioneProdottiProvider` (in memoria, per la sessione).
- **Nessun legame col layer dati generale**: `categorie`, `prodotti` e
  `varianti` **non** sono in `tableSpecs`. La schermata usa store dedicati
  (`_catalogoStoreProvider`, `autoDispose`) che leggono solo quando si apre
  Prodotti; realtime, sync manuale e `invalidateTables` non le toccano.
  Anche `catalogoProvider` è `autoDispose` e **non** osserva
  `datiVersionProvider`: apertura della schermata o "Ricarica" sono gli unici
  momenti in cui si scaricano tabelle e foto. La spunta resta invece fuori
  dall'`autoDispose`, così sopravvive all'uscita.
  Le varianti sono unite al prodotto **per SKU** nel repository, non nel modello.
- **Accesso riservato**: la scheda è attiva solo se l'utente indicato al login
  è `maxim` (`utenteProdotti` in `prodotti_provider.dart`, controllo
  `prodottiAttiviProvider` senza spazi né maiuscole). Per tutti gli altri la
  schermata mostra solo «Non attiva per questo utente.» e **non legge il
  catalogo** (il controllo sta prima di ogni provider). È un filtro di
  interfaccia, non un'autenticazione: l'utente del login è un'etichetta libera
  (chiave delle preferenze) e le policy RLS restano quelle di sempre. Il menu
  laterale continua a mostrare la voce Prodotti a tutti, così l'avviso è
  raggiungibile.
- **Foto e CORS sul web**: `aquavis.it` non manda `Access-Control-Allow-Origin`;
  Flutter web (CanvasKit) scarica i byte via XHR e senza quell'header fallisce,
  mostrando il segnaposto. `ProdottoFoto` passa
  `webHtmlElementStrategy: WebHtmlElementStrategy.prefer`: l'immagine viene
  mostrata da un `<img>` HTML in una platform view, che il browser carica anche
  cross-origin. Su desktop/mobile il parametro è ignorato. Se un domani le foto
  passassero a un host con CORS, si può tornare a `never`.
- **Prezzi**: `formattaEuro`/`PrezzoProdotto` (`prodotto_prezzo.dart`) stanno in
  un widget solo, usato da riga e dettaglio; la regola "listino barrato solo se
  diverso" è `Prodotto.haSconto`. Il confronto tollera i centesimi.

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
limitano i medici passati allo scheduler e anche la singola fascia su cui nasce la proposta — un
medico con fasce in distretti diversi riceve solo quella filtrata; i concordati restano),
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
`test/presentation/medico_edit_fasce_refetch_test.dart` (regressione: la scheda
medico segue il refetch delle fasce — una modifica salvata si vede subito alla
riapertura, e una modifica non salvata non viene sovrascritta dal refetch),
`test/presentation/medico_edit_elimina_e_uscita_test.dart` (regressione: il cestino
sta in app bar e chiede conferma; uscire con fasce o anagrafica modificate e non
salvate chiede conferma, uscire senza modifiche no),
`test/presentation/medico_email_test.dart` e `test/core/medico_email_json_test.dart`
(regressione: `medici.email` compare solo nella scheda del medico, parte dal
valore salvato, viene scritto dal "Salva" e `copyWith(email: null)` lo svuota;
nel JSON la chiave è `email`),
`test/presentation/prodotti_screen_test.dart` (regressione: catalogo diviso per
categoria, listino barrato solo se diverso, varianti, spunta senza overflow a
360px, dettaglio; la scheda è attiva solo per l'utente `maxim` e per gli altri
mostra solo l'avviso senza leggere il catalogo; il tasto email chiede
medico/email, propone l'email del medico, accetta l'inserimento manuale e poi
mostra "Manca configurazione posta."),
`test/presentation/medico_disattivato_test.dart` (regressione: un medico
disattivato non è proposto in Pianifica né selezionabile per un nuovo
appuntamento, ma i suoi appuntamenti esistenti restano; un medico attivo con
sole fasce disattive non è proposto ma resta selezionabile),
`test/presentation/pianifica_filtro_da_medico_test.dart` (regressione: il pulsante filtro su una
riga di Pianifica apre il popup; le spunte partono dallo stato dei filtri attivi, "Filtra" imposta
i soli criteri spuntati, "Spunta tutto" li accende tutti, "Togli filtri" svuota i filtri, "Indietro"
non li tocca),
`test/presentation/riga_appuntamento_filtro_layout_test.dart` (regressione: la card resta compatta
sotto i 96px anche col pulsante filtro, a 360px),
`test/presentation/medici_list_riga_test.dart` (regressione: riga `Distr./Zona` senza
specializzazione in chiaro, senza freccia, date in forma fissa `Ultima Visita : … Prossima : …` con
`__/__/____` quando mancano; la prossima conta solo concordati/confermati futuri, non i proposti né
la stima da `ultimo fatto`; l'ultima è l'ultimo `fatto` non nel futuro),
`test/presentation/medico_riga_switch_layout_test.dart` (regressione: periodicità e switch "Medico
disattivato" stanno sulla stessa riga senza traboccare a 360px),
`test/presentation/prossimi_appuntamenti_gruppi_test.dart` (regressione: i
"Saltati" stanno sotto una sola intestazione, i futuri per giorno),
`test/presentation/calendario_giorno_lista_test.dart` (regressione: toccare un
giorno non apre il dialog, la lista usa la riga compatta di Gestisci e il "+"
apre il nuovo appuntamento sul giorno selezionato),
`test/presentation/appuntamento_dettaglio_test.dart` (regressione: la finestradi dettaglio mostra fascia/medico/zona/distretto; "Annulla appuntamento" chiede
archivia o sposta, "Effettuato" chiede se prefissare; il vecchio appuntamento
cambia stato **solo** dopo che la scheda nuova è stata confermata; un
appuntamento **`fatto` si apre in sola lettura** (solo «Indietro»: niente
"Annulla appuntamento", "Effettuato", "Conferma" né modifica di data/ora/
annotazioni, in qualunque schermata — la cancellazione fisica resta lo swipe
nelle liste); le annotazioni dell'appuntamento si salvano distinte da quelle del medico),
`test/presentation/storico_full_screen_test.dart` (regressione: lo storico mostra
solo i conclusi nel range di default di 30 giorni, una riga per appuntamento con
intestazione di giorno, totale effettuati/annullati/concordati-confermati coerente
con i filtri; concordati e confermati non sono accesi di default ma compaiono se
spuntati nel filtro Stato; la ricerca filtra per medico; toccare una riga apre il
dettaglio in sola lettura).

Smoke test end-to-end contro il backend reale (login anonimo, HomeScreen, Pianifica;
non scrive dati). Solo desktop/mobile: `integration_test` non supporta il web.

```powershell
flutter test integration_test\app_smoke_test.dart -d windows --dart-define-from-file=env.json
```