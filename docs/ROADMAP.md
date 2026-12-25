# AQUAVIS — Roadmap

Funzionalità completate, in corso, da fare e — soprattutto — **deciso di non fare**. Quest'ultima
sezione è la più importante: evita che una sessione futura riproponga scelte già scartate.

Aggiornare questo file **nello stesso commit** della modifica: una funzionalità finita passa da
"In corso/Da fare" a "Fatto"; una scelta scartata va in "Deciso di NON fare" con il motivo.

Stato al **2026-12-25**.

## Fatto

### 2026-11 — Migrazione a Supabase

- Backend Firestore → Supabase (PostgREST, Auth anonima, Realtime), con lo stesso
  comportamento offline-first: cache SQLite + coda di mutazioni FIFO, vista = istantanea + coda.
- Repository Supabase, errori tipizzati, letture paginate verificate.
- Script di migrazione e import in `scripts/supabase/`.
- Il piano completo è in [`archive/pianopassaasupa.md`](archive/pianopassaasupa.md) (storico).

### 2026-12 — Funzionalità e rifiniture

- **Rebrand AQUAVIS**: nome visibile, marchio SVG, icone di tutte le piattaforme, icona adattiva
  Android, web/PWA (manifest, meta iOS).
- **Password del giorno** in login (2026-12-04): filtro di accesso, non autenticazione.
- **Pianifica**: filtri propri (Distretto/Zone/Aree) che rigenerano lo scheduler e limitano la
  singola fascia; filtro da una riga; "Saltati" sotto una sola intestazione; export con
  protezione dal doppio download.
- **Gestisci**: card compatte, filtri condivisi, dettaglio con archivia/sposta, sola lettura per
  gli appuntamenti `fatto`.
- **Calendario**: settimana da lunedì, riepilogo 5+5+5+4+1, lista del giorno, "+" sul giorno.
- **Storico**: tabella dei conclusi + concordati/confermati a richiesta, filtri propri (incluso
  Stato a lista bianca), totali con legenda, ordinamento per data appuntamento o ultima modifica
  (`updatedAt`), dettaglio in sola lettura.
- **Report**: 12 mesi di calendario, barre mensili, torta per distretto, primi 10 medici, visite
  per anno; grafici senza dipendenze.
- **Catalogo prodotti**: sola lettura, categorie, foto, prezzi con listino, varianti, dettaglio,
  foto a schermo intero con zoom, link esterno, dialogo email (senza invio).
- **Periodi non lavorativi** con scheduler che li salta senza spostare la periodicità.
- **Medici**: disattivazione del medico e della singola fascia, email, cestino in AppBar,
  conferma all'uscita con modifiche non salvate, "Salva" come unico punto di scrittura.
- **Prossima e ultima visita** nella lista medici.
- **Storico del medico**: dal pulsante **Storico** nella finestra dei filtri di Pianifica e
  dalla scheda del medico, tutte le visite salvate (anche future, senza proposti) con
  intestazione anagrafica e popup delle fasce.
- **Stamp di versione** `2.0.mmgghhmm` nella Home.
- **Addobbo natalizio** in Home: palline di Natale e foglie d'agrifoglio al centro della AppBar
  dal 21/12 al 6/01 (estremi inclusi), assente fuori dal periodo.

## In corso / da chiudere

- Documentazione riorganizzata in `docs/` (questo lavoro) e rimozione dei file superati.
- File non ancora committati presenti nell'area di lavoro: Report, foto prodotto a schermo
  intero, script di backup/ripristino database, `add_updated_at.sql`. Da rivedere e committare.

## Da fare

- **Invio email dei prodotti** — il dialogo esiste, ma "Invia" mostra «Manca configurazione
  posta.» e chiude. Serve un servizio di posta (SMTP/API) e la scelta di dove mettere le
  credenziali (non nel client).
- **Autenticazione sicura** — l'utente ha chiesto esplicitamente che, quando affronterà
  l'argomento, gli si spieghi come implementare un sistema di password sicuro. Fino a quel
  momento **non** "irrobustire" la password del giorno: sarebbe inutile, perché l'atteso è
  ricalcolabile dentro l'app compilata.

## Deciso di NON fare

| Cosa | Perché |
|---|---|
| **Service worker proprio** | Provato e annullato. Flutter 3.22 genera uno stub che si autodisinstalla; Chrome offriva già "Installa". La diagnosi "Chrome pretende un `fetch`" era sbagliata. Se "Installa" sparisse, rifare quella diagnosi, non questa. |
| **Export medici/fasce nell'app** | Spostato nello script Python `scripts/supabase/export_medici_fasce.py`. Pulsante e use case Dart eliminati: non reintrodurli. Resta invece l'export di Pianifica. |
| **`fl_chart` o altre librerie di grafici** | Il Report ha due grafici: barre con righe/colonne e ciambella con `CustomPainter`. |
| **`build_runner`, `freezed`, `json_serializable`** | Modelli scritti a mano, `fromJson`/`toJson` espliciti. |
| **Rebrand dell'identità** (`applicationId`, nome pacchetto) | Romperebbe gli aggiornamenti dell'app già distribuita. Il nome visibile è AQUAVIS, l'identità resta `com.informatorems.informatoreMS`. |
| **Cancellazioni a cascata** | Le FK sono `ON DELETE RESTRICT`: è il database a rifiutare. Cancellare a cascata un medico si porterebbe dietro appuntamenti storici. |
| **Filtro Prodotti attivo per `maxim`** | Oggi `_prodottiSoloPerMaxim = false`: catalogo visibile a tutti. Riattivabile cambiando la costante; è un filtro di interfaccia, non autenticazione. |
| **Tabelle `appuntamenti` e `storico_appuntamenti`** | Dismesse e rimosse da `create_tables.py`. |
| **Realtime come requisito di correttezza** | È un miglioramento: senza publication l'app funziona con letture su richiesta e coda. |
| **Larghezza fissa dell'app web** | È un `maxWidth: 960` centrato, non una larghezza fissa: su schermi stretti si adatta. |

## Questioni aperte

- Quando riaccendere il filtro Prodotti, se mai.
- Quale sistema di autenticazione sicuro adottare (da affrontare quando l'utente lo chiede).
- Quale servizio di posta usare per l'invio email e dove custodire le credenziali.
- Le foto del catalogo su `aquavis.it` non mandano CORS: per questo la UI usa
  `WebHtmlElementStrategy.prefer`. Se un giorno passassero a un host con CORS, si può tornare a
  `never`.
- Dopo un rebrand, su iPhone nome e icona si aggiornano solo rimuovendo e riaggiungendo la web
  app alla Home; la WebAPK di Chrome si aggiorna da sola al deploy.
- Il Report non ha filtri propri (per scelta attuale). Se servono, vanno decisi e documentati.
