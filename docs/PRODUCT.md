# AQUAVIS — Prodotto

Che cosa deve fare l'applicazione, per chi, e con quali regole di comportamento.
Le regole tecniche che non vanno violate, il perché delle scelte e il loro costo stanno in
[`ARCHITECTURE.md`](ARCHITECTURE.md); lo schema dei dati in [`DATABASE.md`](DATABASE.md).

## Che cos'è

App Flutter per il calendario di un informatore medico scientifico: anagrafica dei medici con
fasce orarie, generazione automatica degli appuntamenti per periodicità, storico delle visite,
report, catalogo prodotti. Backend Supabase. Gira su Android, iOS, web, Windows, macOS e Linux;
l'uso reale è su **web** (installata da Chrome o da Safari) e su **Android**.

- Nome visibile all'utente: **AQUAVIS** ovunque (finestra, scheda, label di piattaforma,
  `manifest.json`, `MaterialApp.title`, `AppConstants.appName`).
- Nome del pacchetto: `informatoreMS20`. `applicationId`: `com.informatorems.informatoreMS`.
  **Non si cambiano**: sono l'identità dell'app già distribuita.
- Il marchio completo (parola + gocce + sottotitolo "DERMOIDRACEUTICA") è in
  `assets/logo/aquavis.svg`, mostrato in Home e nella login. Vedi
  [`DESIGN_SYSTEM.md`](DESIGN_SYSTEM.md) per marchio, icone e colori.

## Utenti e accesso

Non è un'app multiuser: non esistono ruoli, permessi per utente né separazione dei dati.

1. La login chiede una **password del giorno**, calcolata dalla data:
   `<giorno>@<mese>@<anno>!`, es. venerdì 4 dicembre 2026 → `ven@dic@2026!`
   (`lib/core/auth/password_giornaliera.dart`). Il confronto ignora spazi ai bordi e le
   maiuscole. La regola non va mostrata nell'app (campo "Password" e basta).
2. Superato il controllo, l'accesso al backend è il **login anonimo** Supabase
   (`signInAnonymously`). La password del giorno decide *chi apre l'app*, non *cosa può fare
   sui dati*: quello resta nelle policy RLS (ruolo `authenticated`, sessioni anonime incluse).
   È un filtro, **non** una protezione dei dati: la stringa è compilata dentro l'app e finisce
   in `main.dart.js` pubblicato. Vedi la richiesta aperta in [`ROADMAP.md`](ROADMAP.md).
3. L'utente digitato nella login è un'**etichetta libera**, usata come chiave delle preferenze
   locali (es. filtro Prodotti per `maxim`). Non è un'identità verificata.

## Oggetti del dominio

| Oggetto | In breve |
|---|---|
| **Medico** | Anagrafica (`nome`, specializzazione, `periodicitaGiorni` default 30, telefono, email, prodotti, annotazioni), `disattivato`, `calendarioAppuntamentoId` (l'accordo in corso). Ha zero o più fasce. |
| **Fascia oraria** | Come e dove si visita: `nr` (0 = principale), inizio/fine in minuti, giorni della settimana, struttura/indirizzo, distretto/zona/area, `tempoVisitaMinuti`, `slotDisponibili`, `isFittizia` (= "Disattivata"). |
| **Appuntamento** | `data` (`YYYY-MM-DD`), `stato`, note, annotazioni, `fasciaNumero`, `fasciaOrariaId`. |
| **Periodo non lavorativo** | Intervallo di giorni in cui non si lavora per nessuno (ferie, festivi, chiusure). Estremi inclusi. |
| **Anagrafiche territoriali** | ASL → Distretti → Zone; Aree. Usate da fasce e filtri. |
| **Prodotto** | Catalogo di sola lettura: categoria, nome, prezzi, foto, disponibilità, varianti. |

### Stati dell'appuntamento

```
proposto → confermato → concordato → fatto
                         ↘ annullato
```

- **Proposto**: generato dallo scheduler, **non esiste in tabella**. Vive solo in memoria e
  viene rigenerato a ogni `calendarioProvider`; il suo id è un uuid effimero.
- **Confermato**: confermato dall'utente ma non ancora collegato all'anagrafica del medico.
- **Concordato**: collegato al medico tramite `medici.calendarioAppuntamentoId`.
- **Fatto / annullato**: conclusioni. Finiscono nello Storico e, se `fatto`, nel Report.

## Schermate e flussi

### Home

Dashboard con il marchio, le card di riepilogo, il drawer di navigazione e lo **stamp di
versione** `2.0.mmgghhmm` in basso (regola in `CLAUDE.md`). La AppBar non ha titolo: il
marchio sta solo nell'intestazione della dashboard. Nel **periodo natalizio** (dal 21 dicembre
al 6 gennaio, estremi inclusi) al centro della AppBar compaiono due palline di Natale con le
foglie d'agrifoglio; fuori dal periodo l'addobbo non compare e non occupa spazio.

### Pianifica — prossimi appuntamenti

- Lo scheduler propone, per ogni medico attivo, una visita alla periodicità della sua fascia;
  salta i **periodi non lavorativi** e in quei giorni **non applica la periodicità** (riprova
  il giorno dopo), altrimenti una chiusura sposterebbe la visita di un mese.
- I filtri ASL / Distretto / Zone / Aree sono **propri di Pianifica** e limitano sia i medici
  passati allo scheduler sia **la singola fascia** su cui nasce la proposta: un medico con fasce
  in distretti diversi compare solo con la fascia filtrata. La ASL si risolve dal distretto
  della fascia (`distretti.codiceAsl`). Cambiare filtro **rigenera** e ridistribuisce i posti
  di `maxMediciPerGiorno` tra i medici che passano.
- In Pianifica la vista **non riapplica** ASL/Distretto/Zona/Area (lo ha già fatto lo
  scheduler): i concordati di medici esclusi sono righe in tabella e vanno sempre mostrati. Il
  filtro Stato resta di vista.
- Le proposte future sono raggruppate per giorno; i **"Saltati"** stanno sotto una sola
  intestazione.
- Ogni card ha un **pulsante filtro** che apre "Filtra solo quelli :" con distretto/area/zona
  **della fascia dell'appuntamento toccato** (non della principale del medico), spunte
  inizializzate sui filtri già attivi, "Spunta tutto", "Filtra" (scrive gli stessi provider dei
  combo in alto, quindi rigenera), "Togli filtri", "Indietro" (non tocca nulla).
- Dentro la finestra "Filtra solo quelli :", **in cima sopra i tre criteri e affiancati**, ci sono
  "Spunta tutto" e il pulsante **Storico** (icona `history`): due pulsanti tonali, perché in
  fondo come testo semplice passavano inosservati. "Storico" apre lo storico di tutte le visite
  di quel medico (vedi sotto); il popup resta aperto sotto, così tornando indietro le spunte
  sono ancora lì. La riga di Pianifica resta con la sola icona del filtro (nessuna azione in
  più, altezza invariata).
- Esportazione dei prossimi appuntamenti in Excel dall'icona `file_download`
  (`EsportaAppuntamentiUseCase`), protetta da `esportazioneInCorsoProvider`: senza, due tocchi
  ravvicinati producevano due download identici.

### Gestisci — appuntamenti concordati

- Card compatte degli appuntamenti in corso, con i filtri **condivisi** (ASL/Distretto/Zone/
  Aree/Stato), non quelli di Pianifica. Sotto il nome ogni card porta `indirizzo - zona`, senza
  etichette (lo stesso vale per Pianifica e per la lista del giorno del Calendario).
- Toccando una card si apre la finestra di dettaglio: fascia, medico, zona, distretto.
  - "Annulla appuntamento" chiede se **archiviare** o **spostare**; "Effettuato" chiede se
    prefissare. Il vecchio appuntamento cambia stato **solo** dopo la conferma del nuovo.
  - Un appuntamento **`fatto` si apre in sola lettura** (solo «Indietro»): niente modifica di
    data, ora o annotazioni. La cancellazione fisica resta lo swipe nelle liste.
  - Le annotazioni dell'appuntamento (`calendario_appuntamenti.annotazioni`) sono distinte da
    quelle del medico (`medici.annotazioni`).

### Calendario

- Vista mese (settimana **da lunedì a domenica**), giorni di un periodo non lavorativo in
  rosso. Toccando un giorno si apre la lista degli appuntamenti di quel giorno (non un dialog);
  il "+" crea un nuovo appuntamento su quel giorno.
- Sotto il mese, il riepilogo settimanale conta nei blocchi **5+5+5+4+1** allineati alle righe
  del calendario: la prima settimana parte dal lunedì precedente al primo del mese.
- La finestra di dettaglio avverte, **senza bloccare**, se la data cade in un periodo di stop:
  una visita straordinaria deve poter essere salvata.

### Storico

Tabella compatta degli appuntamenti **conclusi** (`fatto`, `annullato`) più, se accesi,
`concordato` e `confermato` ancora in corso.

- Una riga per appuntamento con orario, medico e zona; intestazione che cambia a ogni giorno.
- Ricerca libera sul medico, poi una sola riga con i filtri ASL / Distretto / Zona / Stato e,
  in coda, l'intervallo date compatto (default **ultimi 30 giorni**). Lo Stato è una lista
  bianca: default `{fatto, annullato}`; con tutte le spunte spente la lista è vuota.
  `concordato` e `confermato` sono disponibili ma **spenti di default**. "Proposto" non esiste.
- In fondo i totali dei **filtrati mostrati**: effettuati, annullati e
  concordati/confermati (una voce sola). Ogni riga porta la stessa icona e lo stesso colore
  della voce di totale, che fa così da legenda (spunta verde, X rossa, stretta di mano
  turchese).
- L'icona `sort` ordina per **Data appuntamento** (default) o **Data ultima modifica**
  (`updatedAt` scritto dal database; ripieghi: `dataCreazione`, poi la data della visita).
  Entrambi decrescenti. Con "ultima modifica" le intestazioni diventano "Aggiornati oggi / il …"
  e ogni riga mostra sotto l'orario la data della visita (`gg/mm`).
- Toccando una riga si apre il dettaglio di Gestisci in **sola lettura** (`statico: true`).
- I filtri sono **propri dello Storico**, non quelli di Pianifica o Gestisci. Il filtro Area
  non è mostrato.

### Storico del medico

Aperto dall'icona `history` dentro la finestra "Filtra solo quelli :" di Pianifica e
dall'icona omonima in AppBar nella scheda del medico. Non ha filtri: è la stessa schermata nei
due punti.

- Intestazione con il nome del medico e, sempre presenti, telefono, email, prodotti e
  annotazioni (campo vuoto = `—`). Il pulsante **Fasce orarie (N)** apre un popup con tutte le
  sue fasce: orario, giorni, indirizzo, zona, distretto, area, struttura, durata e "Disattivata"
  per le fasce `isFittizia`.
- Sotto, **tutte** le righe salvate di quel medico: da sempre a sempre, comprese le date
  future, dal più recente al più vecchio. I **proposti** non compaiono: sono generati in
  memoria dallo scheduler, non esistono in tabella.
- Ogni riga porta data (`gg/mm/aaaa`), orario, stato, `indirizzo - zona` della fascia
  dell'appuntamento (ripiego su `fasciaNumero`, poi sulla principale del medico) e le
  **annotazioni dell'appuntamento** (distinte da quelle del medico).

### Report

Solo **visite effettuate** (`fatto`), su **12 mesi di calendario** che finiscono con il mese
corrente. Ogni colonna è un mese intero; il mese corrente è l'unico parziale. Annullati,
concordati e confermati non sono visite; una riga `fatto` con data futura è incoerente e viene
scartata. Distretto dalla **fascia dell'appuntamento** (`fasciaOrariaId`), con ripiego sulla
fascia principale del medico (`nr == 0`), altrimenti "Senza distretto".

Quattro schede:

1. **Riepilogo** — scheda bassa con tre numeri sulla stessa riga: totale delle visite degli
   ultimi 12 mesi, **media mensile** e **media settimanale**. Le medie hanno lo stesso criterio:
   agosto e i periodi non lavorativi configurati non entrano nel divisore (contano solo i mesi e
   le settimane con almeno un giorno lavorativo); le visite restano comunque tutte nel totale.
2. **Barre per mese** — 12 colonne dal più vecchio al corrente, anno sotto la prima colonna e
   sotto gennaio, valori scritti in cima, tooltip su ogni colonna.
3. **Torta per distretto** — quote sul totale; oltre 6 distretti i primi 5 restano distinti e
   la coda diventa "Altri N distretti". La legenda (nome + visite + %) è il canale d'identità,
   non il colore da solo, ed è ordinata **dal distretto con più visite al meno visitato**
   (l'ordine delle fette). Palette categorica fissa.
4. **Primi 10 medici** — dal più visitato, con visite e percentuale sul totale.
5. **Visite per anno** — sempre 4 anni solari (corrente − 3 … corrente), anche a zero; contano
   tutte le visite `fatto`, non solo quelle della finestra di 12 mesi.

Grafici **senza dipendenze** (`presentation/widgets/report_charts.dart`). `reportProvider` è
`autoDispose`, osserva `calendarioProvider.future` e i periodi non lavorativi (per il divisore
delle medie) e non ha filtri propri.

### Medici

- Elenco con riga: `Distr. <nome> · Zona <nome>` (etichette fisse, la specializzazione è solo
  l'icona), poi `Ultima Visita : gg/mm/aaaa   Prossima : gg/mm/aaaa` con `__/__/____` se la
  data manca. La **prossima** è solo un concordato/confermato **futuro** (proposti e stima
  "ultimo fatto + periodicità" non contano). L'**ultima** è il `fatto` più recente non futuro.
- Filtri ASL / Distretto / Zona / Area (provider condivisi con Gestisci), applicati alla fascia
  principale del medico; la ASL si risolve dal distretto.
- I medici **disattivati** sono nascosti di default; il pulsante "occhio" in AppBar li mostra
  (è l'unico posto dove si possono vedere e riattivare).
- Scheda di modifica: anagrafica + fasce. **Specializzazione, Periodo giorni e switch
  "Disattivo"** stanno sulla stessa riga; la periodicità predefinita è 30 giorni.
  - **Riepilogo delle fasce**: prima riga con orario e, accanto, i giorni (la riga è unica:
    il numero della fascia — "principale"/"nr" — non si stampa più accanto all'orario);
    seconda riga con `<indirizzo> • <zona>` **senza etichette** ("Indirizzo:", "Zona:"),
    sempre su **una riga sola** e troncata se non entra (le parti assenti si omettono). Il
    **distretto non compare** nel riepilogo: si sceglie nella scheda della fascia. Le fasce
    disattivate restano riconoscibili dall'icona dell'occhio barrato e dallo sfondo grigio.
  - **Modifica di una fascia**: si apre direttamente la scheda "Fascia", senza i due orologi
    chiesti prima. Lo switch "Disattivata" (solo label, niente sottotitolo) sta **accanto al
    titolo**; Area e Durata (min) condividono una riga (l'area mostra solo il nome, non il
    codice). Orario di inizio e fine si scelgono **dentro** la scheda, subito prima dei giorni.
  - **Il "Salva" è l'unico punto che scrive**: anche la cancellazione di una fascia chiesta
    durante la sessione (`_fasceDaEliminare`) parte da lì. Uscire senza salvare non cambia
    nulla; il `PopScope` avvisa ("Modifiche non salvate") se ci sono modifiche pendenti.
  - Il **cestino** sta in AppBar (in alto a destra) e chiede sempre conferma. Accanto c'è
    l'icona **history**, che apre lo stesso *Storico del medico* di Pianifica; le modifiche
    locali non ancora salvate restano nella scheda e si ritrovano tornando indietro.
  - L'**email** del medico è facoltativa e compare nella scheda e nell'intestazione dello
    **storico del medico**: non è nelle liste né nel dettaglio appuntamento. Cancellarla e
    salvare svuota il campo.
  - Disattivare una fascia (`isFittizia`) **non** è cancellarla: la fascia resta, esce dallo
    scheduler e gli appuntamenti storici continuano a risolvere struttura e indirizzo.

### Periodi non lavorativi

Elenco e editor degli intervalli di stop (data inizio/fine, descrizione). Estremi inclusi.
Agiscono solo sulla **generazione** delle proposte: gli appuntamenti già in tabella restano.

### Catalogo → Prodotti

Di **sola lettura**. Elenco diviso per categoria (una riga per categoria con il conteggio);
dentro ogni gruppo, prodotti in ordine alfabetico.

- Ogni riga: foto 84×84 (`urlfoto`, con segnaposto se manca), nome, prezzo e listino barrato
  solo se diverso; varianti come una riga per attributo (`Formato: 200 ml`); spunta a destra.
  Un articolo non disponibile è attenuato, non spuntabile e marcato "Non disponibile".
- Dettaglio: foto grande, prezzi, disponibilità, varianti come chip, descrizione lunga
  selezionabile (ritorni a capo conservati). La foto si apre a schermo intero con zoom 1×–5×.
- Il campo `url` del prodotto apre il browser di sistema (`http`/`https`; `https://` aggiunto
  se manca lo schema).
- Il pulsante email chiede prima il **medico** (facoltativo) e propone la sua email; senza
  medico si scrive a mano. "Invia" **non spedisce**: mostra «Manca configurazione posta.».
- La spunta dei prodotti selezionati vive in memoria per la sessione.
- L'accesso riservato a `maxim` è **spento**: la scheda è attiva per tutti. Riaccenderlo è una
  costante in `prodotti_provider.dart`; quando è attivo, per gli altri utenti la schermata non
  legge nemmeno il catalogo. È un filtro di interfaccia, non autenticazione.

## Regole di comportamento trasversali

- **Ogni eliminazione chiede conferma**, sempre, incluso lo swipe. Lo swipe è offerto solo dove
  `esisteSuServer` è true: i proposti non hanno nulla da cancellare.
- Una scrittura va **prima su disco** (coda locale) e poi inviata; `synced == false` significa
  "in coda", non errore, e la UI dice "in attesa di connessione".
- Un rifiuto del server si mostra in rosso; nessun "Salvataggio completato" silenzioso.
- Le date mancanti si mostrano come `__/__/____` (vuoto = "nessuna visita", non dato mancante).

## Cosa l'app non fa (per scelta)

- **Non esporta** medici e fasce: l'export è lo script Python
  `scripts/supabase/export_medici_fasce.py`. Il pulsante è stato tolto e l'use case Dart
  eliminato: non reintrodurlo.
- **Non invia email** (il dialogo del catalogo si ferma a «Manca configurazione posta.»).
- **Non modifica il catalogo**: è sola lettura.
- **Non fa cancellazioni a cascata**: il database rifiuta la cancellazione di un padre con
  figli (`ON DELETE RESTRICT`); l'app tenta la sola delete e mostra l'errore.
- **Non ha utenti, ruoli o dati separati per utente**.
- **Non è protetta** da un'autenticazione forte: la password del giorno è un filtro.
