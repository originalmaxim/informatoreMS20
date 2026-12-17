# AQUAVIS — Architettura

Come è organizzata l'app, quali invarianti non vanno violate e perché. Il comportamento
visibile è in [`PRODUCT.md`](PRODUCT.md); le tabelle in [`DATABASE.md`](DATABASE.md).

## Stack e livelli

Flutter + Riverpod. Backend **Supabase** (PostgREST + Auth + Realtime). La migrazione da Firebase
è conclusa lato app; il progetto Firebase storico non si cancella (vedi `DEPLOY.md`).

```
lib/
  core/          modelli puri, costanti, configurazione Supabase, password del giorno
  data/
    remote/      paged_fetch.dart (letture paginate verificate), data_errors.dart
    local/       sqlite_store.dart (cache + coda), mutation.dart, factory di piattaforma
    store/       table_store.dart, row_view.dart, connection_status.dart, data_layer.dart
    sync/        mutation_sync_service.dart (flush FIFO rientrante), realtime_sync.dart
    repositories/  contratti + implementazioni remote/supabase_*.dart
    preferences/ preferenze locali (SharedPreferences)
  domain/
    scheduler/   generazione automatica degli appuntamenti
    usecases/    casi d'uso (es. export Pianifica)
  presentation/
    providers/   provider Riverpod
    screens/     schermate
    widgets/     componenti condivisi
```

Regola di responsabilità: le **schermate** orchestrano e mostrano, i **provider** espongono stato
e azioni, i **repository** solo JSON ↔ modello, lo **store** è l'unico che parla di cache/coda/
rete. Non spostare logica di merge o di stato nella UI.

## Configurazione Supabase

- URL fisso in `lib/core/config/supabase_config.dart`
  (`https://mdlqizmhjwayqqceydmh.supabase.co`, senza `/rest/v1`: lo aggiunge il client).
- Chiave pubblica **non nel repo**: sta in `env.json` (ignorato da git), copiato da
  `env.example.json`, passata con `--dart-define-from-file=env.json`.
- La chiave è pubblica per design; la sicurezza sta nelle policy RLS. Mai nell'app la password
  del database o la `service_role`.
- La chiave finisce **compilata in `main.dart.js`** pubblicato col sito: va tenuto presente, ma
  è previsto.
- Login: `signInAnonymously` dopo la password del giorno. Esiste anche `loginWithEmail` in
  `auth_provider.dart`, ma il percorso usato è quello anonimo.

## Layer dati — invarianti

Il cuore dell'app. Vale per ogni tabella in `tableSpecs` (`data_layer.dart`):

1. `cache` contiene **solo l'ultima istantanea del server** (semplice e verificata).
2. `mutazioni` contiene **solo operazioni non ancora inviate**, in ordine `seq`.
3. La vista dell'app = (server o cache) **+ coda applicata sopra** (`applyMutations`,
   `row_view.dart`).
4. Una scrittura accoda **sempre** prima su disco, poi tenta l'invio (`TableStore.write`).
5. La cache si usa **solo** per `NetworkFailure`; un errore di permessi o di schema risale
   sempre. Mai nascondere un rifiuto dietro dati vecchi.

Altre regole:

- Le letture sono **paginate e verificate** (`paged_fetch.dart`): si controlla che il numero di
  righe lette coincida con il conteggio atteso, altrimenti si segnala.
- Gli errori sono tipizzati (`data_errors.dart`, `classifyError`), non stringhe.
- Il flush è **FIFO e rientrante** (`MutationSyncService`): una sola coda globale, anche con
  più store.
- Dopo un flush riuscito o un evento realtime si incrementa `datiVersionProvider`: è la rete di
  sicurezza che invalida i `FutureProvider`, senza dover elencare le dipendenze a mano.
- Realtime è un **miglioramento, non un requisito**: se la publication non è configurata l'app
  funziona con letture su richiesta e coda.
- `tableSpecs` elenca le tabelle dell'app: `asl`, `distretti`, `zone`, `specializzazioni`,
  `aree`, `medici`, `fasceOrarie`, `calendario_appuntamenti`, `periodi_non_lavorativi`.
  **Il catalogo (`categorie`, `prodotti`, `attributi`, `varianti`) è fuori di proposito**: usa
  store dedicati `autoDispose` che leggono solo quando si apre Prodotti; realtime, sync manuale
  e `invalidateTables` non lo toccano.

### Offline

- Mobile/desktop: cache e coda su **SQLite** (`sqlite_store.dart`).
- Web: `EphemeralStore`, nessuna persistenza locale. Solo online, con errori espliciti. Il
  realtime funziona anche su web.

## Modelli e repository

- Modelli Dart **scritti a mano**: niente `build_runner`, niente `freezed`/`json_serializable`.
  `fromJson`/`toJson`/`copyWith` espliciti.
- I nomi JSON sono quelli Firestore/Postgres (camelCase, anche `"Area"` maiuscolo): vanno
  quotati nel SQL.
- `copyWith` segue il pattern `?? this` per non permettere di svuotare un campo, **tranne**
  `Medico.copyWith(email:)`, che usa un sentinella per distinguere "non passato" da "svuota".
- I repository hanno un contratto astratto e un'implementazione `supabase_*` che traduce solo
  JSON ↔ modello. Nessuna logica di UI o di merge.
- `salva*Provider` restituiscono `WriteResult`: `synced == false` = in coda (non errore);
  `RejectedWriteException` = rifiuto del server da mostrare in rosso.
- Ogni schermata che scrive **deve** gestire `DataException`: niente "Salvataggio completato"
  silenzioso.

## Scheduler

`domain/scheduler` genera le proposte (`proposto`) in memoria a ogni `calendarioProvider`.

- Una proposta per medico attivo, alla periodicità della fascia (`periodicitaGiorni`).
- `maxMediciPerGiorno` distribuisce i posti solo tra i medici che passano i filtri di Pianifica.
- `fasciaAmmessa` (`fasciaPassaFiltri`) limita **anche la singola fascia**: lo slot nasce solo
  su una fascia che rientra nel filtro. Se nessuna fascia ammessa è valida quel giorno, il
  medico non riceve proposta (meglio nessuna riga che una nella sede sbagliata).
- I **periodi non lavorativi** non producono proposte e **non applicano la periodicità**: si
  riprova il giorno dopo, altrimenti una chiusura sposterebbe la visita di un mese.
- I `proposti` **non sono in tabella**, `esisteSuServer` è false, l'id è un uuid effimero
  rigenerato ogni volta.

## Cancellazioni e integrità

- Le foreign key sono `ON DELETE RESTRICT`: cancellare un padre con figli è **rifiutato dal
  database**. L'app tenta la sola delete dell'oggetto e mostra l'errore. **Non esistono
  cancellazioni a cascata nell'app.**
- Di conseguenza: un medico si cancella solo senza appuntamenti né fasce; una fascia solo se
  nessun appuntamento la usa.
- **MAI una `update` su un id non verificato**: in PostgreSQL un UPDATE che non trova righe non
  è un errore, quindi la scrittura "riesce" e la modifica sparisce in silenzio.
  `salvaAppuntamentoProvider` controlla prima se la riga esiste e sceglie `update` o `save`
  (upsert); il repository espone entrambi. Vale in particolare per i proposti.
- Cancellare un proposto non tocca il server (l'id non è in tabella) e non è permanente:
  ricompare alla rigenerazione. Per toglierlo davvero si salva come `annullato`.
- Nella scheda Medici il "Salva" è l'**unico** punto che scrive. Le fasce nuove hanno id
  effimero e la FK sul medico, quindi non si possono scrivere prima; le cancellazioni richieste
  durante la sessione (`_fasceDaEliminare`) partono anch'esse dal "Salva".

## Riverpod

- I repository si costruiscono su un `TableStore` preso da `tableStoreProvider('nomeTabella')`.
- I `FutureProvider` osservano `datiVersionProvider`; `calendarioProvider` osserva anche
  `refreshTriggerProvider` per forzare il refresh dopo un salvataggio.
- **`invalidate` non svuota un provider**: lo marca da rileggere ma continua a esporre il valore
  precedente (`AsyncLoading` con `hasValue == true`) finché la lettura non finisce. Le schermate
  che copiano un provider in stato locale (`MedicoEditScreen._fasce` è il riferimento) devono:
  - allineare la lista locale **a ogni consegna nuova** (identità dell'istanza), non solo quando
    è vuota, altrimenti alla riapertura durante un refetch resta il valore vecchio;
  - non sovrascrivere modifiche locali non salvate (`_modificheLocali`) con una consegna del
    server;
  - invalidare **e attendere** (`await provider.future`) che il refetch finisca prima di
    chiudere, così chi riapre trova già il dato nuovo.

### Gruppi di filtri separati

| Gruppo | Provider | Chi lo usa |
|---|---|---|
| Pianifica | `aslPianificaProvider`, `distrettiPianificaProvider`, `zonePianificaProvider`, `areePianificaProvider` | `calendarioProvider`, combo di Pianifica, filtro da riga |
| Condivisi | `aslSelezionateProvider`, `distrettiSelezionatiProvider`, ecc. | Gestisci, Medici |
| Storico | `aslStoricoProvider`, `distrettiStoricoProvider`, `zoneStoricoProvider`, `statiStoricoProvider` | Storico |

**Non unificarli**: una scelta in Pianifica svuoterebbe Gestisci (o lo Stato dello Storico
svuoterebbe Gestisci). `TripleFilterRow(provider:)` sceglie il gruppo; il default sono i
condivisi. `FiltriProviders` ha i campi `asl` e `stati` proprio per permettere a Pianifica e
Storico di avere i propri; `mostraFiltroAsl` accende il campo solo dove serve (l'elenco Medici
non filtra per ASL).

La ASL non è un campo della fascia né dell'appuntamento: si risolve dal **distretto** della
fascia (`distretti.codiceAsl`). Per questo `fasciaPassaFiltri`/`passaFiltriMedico` ricevono la
mappa `codice → Distretto`; `calendarioProvider` la attende (`distrettoProvider.future`) quando
c'è un filtro ASL attivo, perché una mappa vuota in caricamento escluderebbe tutti i medici e
nessuna proposta nascerebbe.

### Ordinamento

`distrettoProvider`, `zoneProvider` e `areaProvider` riordinano **in ordine alfabetico**
(etichetta/nome, maiuscole ignorate) dopo la lettura. I repository ordinano per chiave (i
distretti per `codice`, le aree per `id` `A001`…), che è l'ordine di inserimento. L'ordinamento
sta nei provider, così vale allo stesso modo per tutte le schermate; `distrettiByAslProvider`
resta libero di usare il codice.

### Preferenze

Le preferenze locali stanno in `data/preferences` (SharedPreferences). La tabella
`configurazioni` esiste in database per una futura sincronizzazione, ma **non è ancora usata**.

## Web e deploy

Comandi, cache, PWA e trappole di Firebase Hosting: [`DEPLOY.md`](DEPLOY.md). Qui solo il
confine architetturale: su web non c'è cache locale, quindi ogni schermata deve reggere un
errore di rete esplicito; la chiave compilata è pubblica e la sicurezza resta nelle RLS.
