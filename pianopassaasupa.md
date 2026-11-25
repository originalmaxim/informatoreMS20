# Piano di migrazione Firebase → Supabase

Data: 2026-11-22
Progetto: informatoreMS20 (Flutter + Riverpod)
Obiettivo: sostituire **tutto** il layer Firebase (Firestore, Firebase Auth, seed, script, configurazioni
di piattaforma) con Supabase, riproducendo il comportamento offline-first che Firestore dava gratis:
letture e scritture disponibili senza rete, sincronizzazione automatica all'arrivo della linea,
aggiornamenti in tempo reale quando la linea c'è.

La logica applicativa (modelli, scheduler, use case, schermate) non deve cambiare comportamento.

Destinatario: implementazione manuale, file per file. Nessun generatore di codice, nessun
`build_runner`, nessuna astrazione "furba": codice esplicito, leggibile, con SQL e mappe scritte a mano.

---

## 0. Stato attuale (verificato sul codice)

| Fase | Stato |
|---|---|
| Schema Supabase (`scripts/supabase/create_tables.py`) | ✅ fatto |
| Copia dati Firestore → Supabase (`scripts/supabase/migrate_data.py`) | ✅ fatto |
| Layer dati dell'app su Supabase | ❌ **non iniziato** — `lib/` non contiene nemmeno la parola "supabase" |
| Dipendenze Flutter | ❌ `pubspec.yaml` ha ancora `firebase_core`, `firebase_auth`, `cloud_firestore` |
| Repository | ❌ tutti e 10 sono ancora `lib/data/repositories/remote/firebase_*.dart` |
| Configurazione piattaforma | ❌ `firebase.json`, `google-services.json`, plugin Gradle, CDN Firebase in `web/index.html` |
| Cache offline / coda scritture | ❌ assente; `PendingOperationsService`/`SyncService` sono stub vuoti e mai chiamati |
| Script Python | ⚠️ solo quelli di migrazione; `firebase_client.py` e gli entry point usano ancora `firebase-admin` |

Dimensione dati attuale (da `scripts/export_informatorems.xlsx`): **204 medici**, **303 fasce orarie**.
Oggi sotto il limite di 1000 righe, ma `calendario_appuntamenti` cresce e non ha un tetto.

---

## 1. Che cosa faceva Firestore e che cosa dobbiamo riprodurre

In una versione precedente di questo piano la coda di scrittura era stata esclusa, sul presupposto che
"l'app è quasi sempre online". È una scelta troppo prudente: una scrittura rifiutata offline è un dato
perso, e il comportamento cambierebbe rispetto a oggi. Riproduciamo il modello completo.

### 1.1 Il modello di Firestore, in breve

Firestore mobile non è "server con cache": è **scrittura locale ottimistica con sincronizzazione in
background**. Per la precisione:

1. la scrittura viene applicata **subito** a un database locale;
2. la `Future` di scrittura si completa immediatamente (non aspetta il server);
3. la query locale restituisce i dati locali **più** le scritture non ancora confermate;
4. in background l'SDK invia la coda di scritture quando c'è rete;
5. se il server rifiuta (regole, dati non validi), l'SDK **annulla** la scrittura locale e l'errore
   arriva al chiamante;
6. su due dispositivi vince l'ultima scrittura arrivata (**last-write-wins** sul documento).

Non c'è magia: c'è un database locale, una coda persistente e una regola di conflitto. Sono tre cose
che possiamo scrivere in Dart con SQLite.

### 1.2 Traduzione nel nostro progetto

| Comportamento Firestore | Come lo riproduciamo |
|---|---|
| Database locale | Tabella SQLite `cache` (ultima istantanea del server, per tabella) |
| Coda persistente | Tabella SQLite `mutazioni` (operazioni non ancora inviate, in ordine) |
| Query locale + scritture pendenti | `getAll()` = righe lette (server o cache) **+ applicazione della coda** |
| Invio automatico in background | `MutationSyncService`: flush FIFO con retry e backoff |
| Aggiornamenti in tempo reale | Channel Realtime Supabase su `postgres_changes` |
| Conflitti | Last-write-wins per riga (identico al `set()` di Firestore usato oggi) |
| Scritture offline perse | Nessuna: restano in coda su disco e partono al riavvio successivo |

### 1.3 Perché è fattibile senza complicazioni

Tutte le operazioni che il codice esegue oggi sono **idempotenti**: ripeterle due volte dà lo stesso
risultato.

| Metodo dei repository | Operazione | Idempotente |
|---|---|---|
| `save(x)` | `upsert` con PK già generata client-side (`uuid`) | ✅ |
| `updateStato(id, stato)` | `update ... set stato=? where id=?` | ✅ |
| `delete(id)` | `delete where id=?` | ✅ |
| `deleteByMedicoId(id)` | `delete where "idMedico"=?` | ✅ |
| `save` fascia con `deleted: true` | soft-delete = update | ✅ |

Non esistono incrementi server-side, contatori, né insert con id generato dal server. Quindi la coda
non ha bisogno di un registro di deduplica: se un invio riesce ma la conferma va persa, il nuovo
tentativo è innocuo. **Questa è la condizione che rende il modello semplice.** Va mantenuta: se in
futuro si aggiunge un'operazione non idempotente (es. `set contatore = contatore + 1`), va gestita
diversamente.

---

## 2. Regole non negoziabili

1. **Mai dati parziali in silenzio.** Se una lettura non restituisce tutto quello che il server dichiara
   di avere, si lancia un'eccezione.
2. **Meglio fermarsi che calcolare su dati incompleti.** Uno scheduler che gira su fasce parziali
   produce appuntamenti sbagliati senza errore visibile.
3. **Nessun errore nascosto.** Nessun `catch` che ingoia, nessun `?? []` su un dato necessario al
   calcolo, nessun "Salvataggio completato" quando il salvataggio non è andato a buon fine.
4. **La cache non può mascherare un errore del server.** Si usa la cache **solo** per problemi di rete
   (timeout o connessione assente). Un errore di permessi, schema o dati risale sempre.
5. **Nessuna operazione in coda si perde.** Un'operazione esce dalla coda solo per due motivi: invio
   riuscito, oppure scarto esplicito dell'utente. Un errore definitivo la sposta in stato "fallita" e
   la mostra in UI; non la cancella.
6. **Web = solo online.** Su web non ci sono cache né coda (niente SQLite in un browser). Gli
   aggiornamenti in tempo reale invece ci sono.
7. **Codice semplice.** Niente `build_runner`, niente code generation, niente generics spinti o
   metaprogrammazione. SQL esplicito, classi normali, mappe `<String, dynamic>`.

---

## 3. Architettura target

```
presentation/providers  (Riverpod — API pubblica invariata per le schermate)
          │
          ▼
data/repositories/remote/supabase_*_repository.dart   ← solo map toJson/fromJson
          │  usa
          ▼
data/store/table_store.dart      ← per una tabella: lettura = (server|cache) + coda,
          │                        scrittura = coda + cache, verifica conteggi
          ├── data/remote/paged_fetch.dart        (paginazione + verifica)
          ├── data/local/local_store.dart         (cache SQLite + coda mutazioni)
          └── data/remote/connection_status.dart  (offline, tabelle da cache)
          │
          ▼
data/sync/mutation_sync_service.dart   (flush FIFO con retry/backoff)
data/sync/realtime_sync.dart           (postgres_changes → refetch verificato)
```

Tre invarianti da tenere a mente in ogni punto del codice:

1. **La cache contiene solo l'ultima istantanea del server**, senza operazioni pendenti.
2. **La coda contiene solo operazioni non ancora inviate**, in ordine di inserimento.
3. **La vista dell'app = (server o cache) + coda applicata sopra.** Mai il contrario.

Il punto 3 è quello che fa funzionare tutto: non esistono "righe ottimistiche" sparse nel database
locale, quindi non c'è niente da disfare quando un invio fallisce. Far fallire un'operazione = togliere
quella riga dalla coda; la vista torna automaticamente al dato del server.

---

## 4. Mappatura Firebase → Supabase

### 4.1 Collection → tabelle

| Collection Firestore | Tabella Supabase | PK |
|---|---|---|
| `asl` | `asl` | `codice` (integer) |
| `distretti` | `distretti` | `codice` (integer) |
| `zone` | `zone` | `id` (text) |
| `specializzazioni` | `specializzazioni` | `id` (text) |
| `aree` | `aree` | `id` (text) |
| `medici` | `medici` | `id` (text/UUID) |
| `fasceOrarie` | `fasceOrarie` | `id` (text/UUID) |
| `calendario_appuntamenti` | `calendario_appuntamenti` | `id` (text/UUID) |
| `appuntamenti` | `appuntamenti` | `id` (text/UUID) |
| `storico_appuntamenti` | `storico_appuntamenti` | `id` (text/UUID) |

Schema già creato: le colonne mantengono **esattamente** i nomi dei campi Firestore (`idMedico`,
`codiceAsl`, `dataOraInizio`, `"Area"`), le date sono `text` ISO-8601, `giorniSettimana` è `text[]`.
Conseguenza: `toJson()`/`fromJson()` dei modelli restano invariati.

### 4.2 Operazioni

| Firestore | Supabase (supabase-dart) |
|---|---|
| `collection(x).get()` | `from(x).select()` + paginazione (§5) |
| `doc(id).set(json)` | `from(x).upsert(json, onConflict: 'id')` |
| `doc(id).update({...})` | `from(x).update({...}).eq('id', id)` |
| `doc(id).delete()` | `from(x).delete().eq('id', id)` |
| `.where('idMedico', isEqualTo: v)` | filtro in memoria (§5.6) |
| `.orderBy('codice')` | `.order('codice')` (solo dentro la lettura paginata) |

### 4.3 Autenticazione

| Firebase | Supabase |
|---|---|
| `FirebaseAuth.instance.signInAnonymously()` | `Supabase.instance.client.auth.signInAnonymously()` |
| `signOut()` | `signOut()` |
| `signInWithEmailAndPassword(...)` | `signInWithEmailAndPassword(email:..., password:...)` |
| `FirebaseAuthException` | `AuthException` |

L'utente anonimo Supabase ha ruolo `authenticated`: abilitare *Authentication → Providers → Anonymous*.
La sessione è persistita su disco da GoTrue, quindi il login **sopravvive a un riavvio offline**; solo
il primo login richiede rete (come oggi con Firebase).

### 4.4 Realtime: prerequisiti lato Supabase

Da fare una volta, in Dashboard o via SQL:

1. *Database → Replication → supabase_realtime*: aggiungere le tabelle alla publication
   (equivalente SQL: `alter publication supabase_realtime add table public.medici;` ecc.).
2. Verificare che le policy RLS permettano `select` al ruolo `authenticated` (già previsto dallo schema
   attuale): Realtime consegna gli eventi solo per le righe che l'utente può leggere.
3. Nessun `REPLICA IDENTITY FULL` necessario: per update/delete basta la chiave primaria, che
   `postgres_changes` include sempre.

---

## 5. Letture: paginazione con verifica obbligatoria

### 5.1 Il problema

Supabase espone il database tramite PostgREST, che applica `db-max-rows` (default **1000**). Una
`select()` che supera il limite restituisce **le prime 1000 righe, senza errore**. Il troncamento è
invisibile: nessuna eccezione, solo numeri sbagliati.

Conseguenze concrete se non gestito, sul codice attuale:

- `fasceOrarieProvider` (`medici_provider.dart:155`) restituisce meno fasce → `zonaPerMedico`,
  `distrettoPerMedico`, `areaPerMedicoMapProvider` incompleti → filtri che restituiscono meno medici;
- `calendarioProvider` (`calendario_provider.dart:133`) legge meno appuntamenti esistenti → lo
  scheduler non vede certi impegni e genera doppioni in date occupate;
- nessuno dei due casi produce un errore visibile.

### 5.2 Regola

Ogni lettura completa:

1. chiede al server anche il **conteggio totale** (`CountOption.exact`);
2. scarica a pagine finché `righe lette < conteggio`;
3. verifica che lette == conteggio, altrimenti **eccezione**;
4. verifica che non ci siano PK duplicate;
5. se una pagina torna vuota prima di raggiungere il conteggio → **eccezione**;
6. ordina sempre per PK: `OFFSET`/`LIMIT` senza ordine stabile fa saltare o duplicare righe.

Il ciclo usa il **conteggio**, non la lunghezza della pagina: così non dipende dal valore di `max-rows`
configurato nel progetto.

### 5.3 File: `lib/data/remote/paged_fetch.dart`

Funzione pura, senza dipendenze da Supabase: testabile senza rete.

```dart
import 'package:informatoreMS20/data/remote/data_errors.dart';

/// Esito di una singola pagina.
class PageResult {
  final List<Map<String, dynamic>> rows;
  final int? total; // valorizzato solo quando richiesto
  const PageResult({required this.rows, this.total});
}

typedef PageFetcher = Future<PageResult> Function({
  required int from,
  required int to,
  required bool withCount,
});

/// Scarica TUTTE le righe di una tabella e verifica che siano tutte.
Future<List<Map<String, dynamic>>> fetchAllPaged({
  required String table,
  required String pk,
  required PageFetcher fetchPage,
  int pageSize = 1000,
}) async {
  final first = await fetchPage(from: 0, to: pageSize - 1, withCount: true);
  final int? total = first.total;
  if (total == null) {
    throw DataException(
      'Conteggio non restituito dal server per la tabella "$table". '
      'Impossibile verificare che la lettura sia completa.',
    );
  }

  final rows = <Map<String, dynamic>>[...first.rows];

  while (rows.length < total) {
    final page = await fetchPage(
      from: rows.length,
      to: rows.length + pageSize - 1,
      withCount: false,
    );
    if (page.rows.isEmpty) {
      throw PartialDataException(
          table: table, expected: total, received: rows.length);
    }
    rows.addAll(page.rows);
  }

  if (rows.length != total) {
    throw PartialDataException(
        table: table, expected: total, received: rows.length);
  }

  // PK duplicate = pagine incoerenti (tipico di OFFSET senza ORDER BY stabile).
  final seen = <String>{};
  for (final row in rows) {
    final id = row[pk]?.toString();
    if (id == null || id.isEmpty) {
      throw DataException(
          'Riga senza chiave primaria "$pk" nella tabella "$table".');
    }
    if (!seen.add(id)) {
      throw DataException(
          'Chiave primaria duplicata "$id" nella tabella "$table": '
          'lettura paginata incoerente.');
    }
  }

  return rows;
}
```

### 5.4 Lettura di una pagina da Supabase

Un solo punto che parla con PostgREST, isolato apposta: se la firma dell'API cambia tra versioni di
`supabase_flutter`, si adatta **solo** questa funzione.

```dart
// in lib/data/store/table_store.dart
// bindTo: 2.9.1 (postgrest fissato da supabase_flutter 2.18.3)
Future<PageResult> _fetchPage({
  required int from,
  required int to,
  required bool withCount,
}) {
  return _guard(() async {
    // API verificata sui sorgenti di postgrest 2.9.1:
    // - select() NON accetta `count:`; il conteggio si chiede con .count(...)
    // - .count(...) cambia il tipo di ritorno in ResponsePostgrestBuilder, che
    //   NON espone più order()/range(). Quindi order() e range() vanno PRIMA.
    if (withCount) {
      final response = await _db
          .from(table)
          .select('*')
          .order(pk, ascending: true)
          .range(from, to)
          .count(CountOption.exact);
      return PageResult(
        rows: response.data.map((r) => Map<String, dynamic>.from(r)).toList(),
        total: response.count,
      );
    }

    final rows = await _db
        .from(table)
        .select('*')
        .order(pk, ascending: true)
        .range(from, to);
    return PageResult(
      rows: rows.map((r) => Map<String, dynamic>.from(r)).toList(),
      total: null,
    );
  });
}
```

Attenzione a due dettagli verificati nel codice della libreria:

- `PostgrestResponse.count` è dichiarato `int` (non `int?`). Il pacchetto lo assegna con
  `count: count!`, quindi se il server non invia l'header `Content-Range` (per esempio dietro un proxy
  che lo rimuove) si ottiene un `Null check operator used on a null value` **dentro la libreria**.
  `classifyError` lo traduce in `DataException` ("Errore inatteso"), quindi non può diventare una
  lettura parziale accettata: il ciclo si interrompe con un errore. È il comportamento voluto, ma va
  detto: se compare quel messaggio, la causa è l'header mancante, non il nostro codice.
- `postgrest` ha un retry automatico attivo per default (`enabled = true`, `count = 3`) **solo sui
  metodi GET/HEAD** e solo per i codici in `defaultRetryableStatusCodes`. Le scritture (POST/PATCH/
  DELETE) **non** vengono ritentate dalla libreria: la nostra coda è l'unico meccanismo di retry. Per
  non avere due retry sovrapposti sulle letture, conviene disattivarlo e lasciare il controllo a
  `MutationSyncService`/al chiamante: `.retry(enabled: false)` va applicato **prima** di `.order()` e
  `.range()` (è disponibile su `PostgrestBuilder`, non sui builder successivi).

Versione semplificata con retry disattivato:

```dart
Future<PageResult> _fetchPage({
  required int from,
  required int to,
  required bool withCount,
}) {
  return _guard(() async {
    final base = _db.from(table).select('*').retry(enabled: false);
    if (withCount) {
      final response = await base
          .order(pk, ascending: true)
          .range(from, to)
          .count(CountOption.exact);
      return PageResult(
        rows: response.data.map((r) => Map<String, dynamic>.from(r)).toList(),
        total: response.count,
      );
    }
    final rows = await base.order(pk, ascending: true).range(from, to);
    return PageResult(
      rows: rows.map((r) => Map<String, dynamic>.from(r)).toList(),
      total: null,
    );
  });
}
```

Il retry della libreria non è comunque dannoso sulle letture (sono idempotenti), ma va lasciato in un
solo posto, altrimenti lo stesso errore viene ritentato due volte con attese sommate.

Un'ultima nota: `.order(pk, ascending: true)` è necessario esplicitamente perché il default è
`ascending = false` (verificato nel sorgente).

### 5.5 Errori tipizzati: `lib/data/remote/data_errors.dart`

```dart
/// Errore del layer dati.
class DataException implements Exception {
  DataException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Il server ha dichiarato un totale diverso dalle righe scaricate.
class PartialDataException extends DataException {
  PartialDataException({
    required this.table,
    required this.expected,
    required this.received,
  }) : super(
    'Lettura incompleta della tabella "$table": il server dichiara $expected righe, '
    'ne sono state ricevute $received. Operazione interrotta per non lavorare '
    'su dati parziali.',
  );
  final String table;
  final int expected;
  final int received;
}

/// Server irraggiungibile (timeout, connessione assente).
/// Unico caso in cui si usa la cache e in cui la coda resta in attesa.
class NetworkFailure extends DataException {
  NetworkFailure(super.message, this.cause);
  final Object cause;
}

/// Errore temporaneo lato server (5xx, 429): si ritenta, ma NON si usa la cache.
class RetryableFailure extends DataException {
  RetryableFailure(super.message, this.statusCode);
  final int statusCode;
}

/// Il server ha rifiutato la scrittura (permessi, vincoli, dati non validi).
/// Non si ritenta: l'operazione va in stato "fallita" e va mostrata all'utente.
class RejectedWriteException extends DataException {
  RejectedWriteException(super.message, this.statusCode, this.risposta);
  final int statusCode;
  final String risposta;
}

/// Web: si è tentato di scrivere senza rete (nessuna coda disponibile).
class OfflineWriteException extends DataException {
  OfflineWriteException(super.message);
}
```

Classificazione degli errori, in un solo punto:

```dart
DataException classifyError(Object error) {
  if (error is DataException) return error;

  if (error is TimeoutException) {
    return NetworkFailure('Timeout nella comunicazione con il server.', error);
  }
  if (error is http.ClientException) {
    return NetworkFailure('Rete non disponibile: ${error.message}', error);
  }
  if (error is PostgrestException) {
    final status = error.code == null ? 0 : int.tryParse(error.code!) ?? 0;
    if (status >= 500 || status == 429) {
      return RetryableFailure(error.message, status);
    }
    return RejectedWriteException(
        error.message, status, (error.details ?? error.hint ?? '').toString());
  }
  return DataException('Errore inatteso: $error');
}
```

### 5.6 Filtri in memoria

`getByMedicoId`, `getById`, `getByAsl` **non** fanno una seconda query: filtrano la lista già letta
(server o cache, con la coda applicata). Così funzionano anche offline, non possono essere troncati e
c'è un solo punto da verificare.

```dart
@override
Future<List<FasciaOraria>> getByMedicoId(String medicoId) async {
  final all = await getAll();
  return all.where((f) => f.idMedico == medicoId).toList()
    ..sort((a, b) => a.nr.compareTo(b.nr));
}
```

Semantica identica all'attuale `FirebaseFasciaOrariaRepository` (filtro `!deleted`, ordinamento per
`idMedico`/`nr` in `getAll`).

---

## 6. Stato locale: cache + coda di scritture

### 6.1 Schema SQLite

Due tabelle. La cache contiene **solo l'istantanea del server**; la coda contiene **solo le operazioni
non ancora inviate**.

```sql
-- Ultima istantanea completa e verificata del server, una riga per tabella.
create table cache (
  table_name text primary key,
  payload    text not null,   -- JSON: lista di righe, esattamente come dal server
  row_count  integer not null,-- righe dichiarate dal server
  updated_at text not null    -- ISO-8601
);

-- Operazioni non ancora inviate, in ordine di inserimento.
create table mutazioni (
  seq        integer primary key autoincrement,
  id         text not null unique,      -- uuid della mutazione
  table_name text not null,
  pk_col     text not null,             -- 'id' oppure 'codice'
  tipo       text not null,             -- 'upsert' | 'update' | 'delete' | 'deleteWhere'
  riga_pk    text,                      -- valore della PK (null per deleteWhere)
  filtro_col text,                      -- colonna filtro (solo deleteWhere)
  filtro_val text,                      -- valore filtro (solo deleteWhere)
  payload    text not null,             -- JSON: riga (upsert) o colonne (update/deleteWhere={})
  created_at text not null,
  tentativi  integer not null default 0,
  stato      text not null default 'pending', -- 'pending' | 'failed'
  ultimo_errore text
);

create index idx_mutazioni_seq on mutazioni (seq);
create index idx_mutazioni_stato on mutazioni (stato);
```

`seq` è un intero monotono: è l'ordine FIFO della coda. Non si usa `created_at` perché più operazioni
possono avvenire nello stesso millisecondo e l'ordine deve essere stabile.

### 6.2 Perché due tabelle e non "righe ottimistiche"

Con più tabelle si potrebbe scrivere direttamente le righe modificate e marcarla "pending", applicando
poi le modifiche al server. Funziona, ma richiede di **annullare** la modifica locale quando il server
rifiuta: per ogni tabella servirebbe lo stato precedente della riga, e la logica di rollback è dove si
nascondono i bug.

Separando snapshot e coda, "annullare" significa **togliere una riga da `mutazioni`**: la vista torna da
sola al dato del server. Lo stesso codice gestisce anche i casi in cui il server risponde con valori
diversi da quelli inviati.

### 6.3 File: `lib/data/local/mutation.dart`

```dart
enum TipoMutazione { upsert, update, delete, deleteWhere }

class Mutation {
  const Mutation({
    required this.id,
    required this.table,
    required this.pkCol,
    required this.tipo,
    required this.payload,
    required this.createdAt,
    this.rigaPk,
    this.filtroCol,
    this.filtroVal,
    this.tentativi = 0,
    this.stato = 'pending',
    this.ultimoErrore,
  });

  final String id;
  final String table;
  final String pkCol;
  final TipoMutazione tipo;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  final String? rigaPk;    // upsert / update / delete
  final String? filtroCol; // deleteWhere
  final String? filtroVal;

  final int tentativi;
  final String stato;      // 'pending' | 'failed'
  final String? ultimoErrore;

  bool get isFailed => stato == 'failed';
  bool get needsNetworkTable => tipo == TipoMutazione.upsert ||
      tipo == TipoMutazione.update ||
      tipo == TipoMutazione.delete;
}
```

Costruttori statici, per renderli espliciti nei repository:

```dart
Mutation.upsert(String table, String pkCol, Map<String, dynamic> json)
Mutation.update(String table, String pkCol, String id, Map<String, dynamic> values)
Mutation.delete(String table, String pkCol, String id)
Mutation.deleteWhere(String table, String pkCol, String col, Object value)
```

### 6.4 File: `lib/data/local/local_store.dart` — interfaccia

```dart
class CachedRows {
  const CachedRows(this.rows, this.updatedAt);
  final List<Map<String, dynamic>> rows;
  final DateTime updatedAt;
}

/// Esito di una scrittura, restituito al chiamante.
class WriteResult {
  const WriteResult({required this.mutationId, required this.synced});

  /// Id della mutazione accodata. Sempre valorizzato.
  final String mutationId;

  /// true  = il server ha già confermato (web, o scrittura andata a buon fine).
  /// false = è in coda, verrà inviata dal sync.
  final bool synced;
}

abstract class LocalStore {
  // --- cache (istantanea server) ---
  Future<void> putSnapshot(String table, List<Map<String, dynamic>> rows);
  Future<CachedRows?> getSnapshot(String table, {required Duration maxAge});
  Future<void> clearSnapshot(String table);

  // --- coda mutazioni ---
  Future<void> enqueue(Mutation m);
  Future<List<Mutation>> pendingMutations();          // solo stato 'pending', ordine seq
  Future<List<Mutation>> failedMutations();
  Future<int> pendingCount();
  Future<int> failedCount();
  Future<Mutation?> mutationById(String id);
  Future<void> removeMutation(String id);
  Future<void> markFailed(String id, String errore);
  Future<void> incrementAttempts(String id);
  Future<void> requeueFailed(String id);              // 'failed' -> 'pending', azzera tentativi
  Future<void> clearMutations();                      // logout
}

/// Nessuna persistenza (web).
class EphemeralStore implements LocalStore {
  // Ogni metodo è un no-op sui dati; la coda risulta sempre vuota.
  // Su web una scrittura offline fallisce subito con OfflineWriteException.
}
```

`mutationById` serve perché il sync deve poter rileggere payload e `tentativi` della mutazione
**dal database** prima di ritentarla: `requeueFailed(id)` cambia solo lo stato, e una `Mutation` in
memoria sarebbe una copia vecchia. Non si tiene nessuno stato della coda in memoria: la fonte di verità
è sempre la tabella `mutazioni`.

### 6.5 File: `lib/data/local/sqlite_store.dart` — implementazione

```dart
class SqliteStore implements LocalStore {
  Database? _db;

  static const String _dbName = 'informatore_dati.db';
  static const int _dbVersion = 1;

  Future<Database> _open() async {
    if (_db != null) return _db!;
    // Su Android/iOS/macOS `getDatabasesPath()` restituisce la cartella dati
    // dell'app. Su Windows/Linux con FFI restituisce invece una cartella
    // relativa alla working directory (<cwd>/.dart_tool/sqflite_common_ffi/databases):
    // è il default verificato in sqflite_common_ffi. Per un'app desktop
    // installata va impostato un percorso stabile in %APPDATA% / ~/.local/share,
    // altrimenti la cache e la coda cambiano posto se l'app viene avviata con
    // una working directory diversa.
    final dir = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dir, _dbName),
      version: _dbVersion,
      onCreate: _createSchema,
      onUpgrade: (db, oldVersion, newVersion) async {
        // Cambio di formato: si riparte pulito. La coda va persa di proposito
        // (formato non compatibile) e va segnalato nel CHANGELOG.
        await db.execute('drop table if exists cache');
        await db.execute('drop table if exists mutazioni');
        await _createSchema(db);
      },
    );
    return _db!;
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      create table cache (
        table_name text primary key,
        payload    text not null,
        row_count  integer not null,
        updated_at text not null
      )
    ''');
    await db.execute('''
      create table mutazioni (
        seq integer primary key autoincrement,
        id text not null unique,
        table_name text not null,
        pk_col text not null,
        tipo text not null,
        riga_pk text,
        filtro_col text,
        filtro_val text,
        payload text not null,
        created_at text not null,
        tentativi integer not null default 0,
        stato text not null default 'pending',
        ultimo_errore text
      )
    ''');
    await db.execute('create index idx_mutazioni_seq on mutazioni (seq)');
    await db.execute('create index idx_mutazioni_stato on mutazioni (stato)');
  }

  @override
  Future<void> putSnapshot(String table, List<Map<String, dynamic>> rows) async {
    final db = await _open();
    await db.insert(
      'cache',
      {
        'table_name': table,
        'payload': jsonEncode(rows),
        'row_count': rows.length,
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<CachedRows?> getSnapshot(String table, {required Duration maxAge}) async {
    final db = await _open();
    final result = await db.query('cache',
        where: 'table_name = ?', whereArgs: [table], limit: 1);
    if (result.isEmpty) return null;

    final row = result.first;
    final updatedAt = DateTime.parse(row['updated_at'] as String);
    if (DateTime.now().difference(updatedAt) > maxAge) {
      await clearSnapshot(table);
      return null; // troppo vecchia: meglio l'errore che dati fuorvianti
    }

    try {
      final decoded = jsonDecode(row['payload'] as String) as List<dynamic>;
      final rows = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (rows.length != (row['row_count'] as int)) {
        await clearSnapshot(table);
        return null; // cache corrotta: non va servita
      }
      return CachedRows(rows, updatedAt);
    } catch (_) {
      await clearSnapshot(table);
      return null;
    }
  }

  @override
  Future<void> enqueue(Mutation m) async {
    final db = await _open();
    await db.insert('mutazioni', {
      'id': m.id,
      'table_name': m.table,
      'pk_col': m.pkCol,
      'tipo': m.tipo.name,
      'riga_pk': m.rigaPk,
      'filtro_col': m.filtroCol,
      'filtro_val': m.filtroVal,
      'payload': jsonEncode(m.payload),
      'created_at': m.createdAt.toIso8601String(),
      'tentativi': m.tentativi,
      'stato': m.stato,
      'ultimo_errore': m.ultimoErrore,
    });
  }

  @override
  Future<List<Mutation>> pendingMutations() async {
    final db = await _open();
    final rows = await db.query('mutazioni',
        where: 'stato = ?', whereArgs: ['pending'], orderBy: 'seq asc');
    return rows.map(_toMutation).toList();
  }

  Mutation _toMutation(Map<String, Object?> r) {
    return Mutation(
      id: r['id'] as String,
      table: r['table_name'] as String,
      pkCol: r['pk_col'] as String,
      tipo: TipoMutazione.values.byName(r['tipo'] as String),
      rigaPk: r['riga_pk'] as String?,
      filtroCol: r['filtro_col'] as String?,
      filtroVal: r['filtro_val'] as String?,
      payload: Map<String, dynamic>.from(
          jsonDecode(r['payload'] as String) as Map),
      createdAt: DateTime.parse(r['created_at'] as String),
      tentativi: r['tentativi'] as int,
      stato: r['stato'] as String,
      ultimoErrore: r['ultimo_errore'] as String?,
    );
  }
  // ... removeMutation, markFailed, incrementAttempts, requeueFailed,
  //     failedMutations, pendingCount, clearSnapshot: UPDATE/DELETE banali.
}
```

### 6.6 File: `lib/data/store/row_view.dart` — applicare la coda

Funzione pura, testabile senza rete né database. È il cuore della "query locale":

```dart
/// Restituisce la vista dell'app: istantanea del server + coda applicata sopra.
/// L'ordine della coda è quello di inserimento: l'ultima operazione vince.
List<Map<String, dynamic>> applyMutations({
  required String table,
  required String pkCol,
  required List<Map<String, dynamic>> snapshot,
  required List<Mutation> mutazioni,
}) {
  // copia superficiale delle righe: non modifichiamo quelle in cache
  final righe = <String, Map<String, dynamic>>{};
  final ordine = <String>[];
  for (final r in snapshot) {
    final key = r[pkCol].toString();
    righe[key] = Map<String, dynamic>.from(r);
    ordine.add(key);
  }

  for (final m in mutazioni) {
    if (m.table != table) continue;
    switch (m.tipo) {
      case TipoMutazione.upsert:
        final key = m.payload[pkCol].toString();
        if (!righe.containsKey(key)) ordine.add(key);
        righe[key] = Map<String, dynamic>.from(m.payload);
      case TipoMutazione.update:
        final key = m.rigaPk!;
        final esistente = righe[key];
        if (esistente == null) {
          // La riga non era nell'istantanea (creata su un altro device):
          // si applica comunque; i campi mancanti arriveranno col refetch.
          righe[key] = {...m.payload, pkCol: key};
        } else {
          righe[key] = {...esistente, ...m.payload};
        }
      case TipoMutazione.delete:
        righe.remove(m.rigaPk!);
        ordine.remove(m.rigaPk!);
      case TipoMutazione.deleteWhere:
        final chiavi = righe.entries
            .where((e) => e.value[m.filtroCol]?.toString() == m.filtroVal)
            .map((e) => e.key)
            .toList();
        for (final k in chiavi) {
          righe.remove(k);
          ordine.remove(k);
        }
    }
  }

  return [for (final k in ordine) righe[k]!];
}
```

### 6.7 File: `lib/data/store/table_store.dart`

Una istanza per tabella. I repository non conoscono né cache né coda: chiamano solo questo.

```dart
class TableStore {
  TableStore({
    required this.table,
    required this.pk,
    required this.local,
    required this.connection,
    required this.sync,
  });

  final String table;
  final String pk;
  final LocalStore local;
  final ConnectionStatus connection;

  /// Il servizio di flush. Creato una volta sola e condiviso da tutte le
  /// tabelle: la coda è unica e l'ordine FIFO è globale. `TableStore` non
  /// crea mai un flush per conto suo.
  final MutationSyncService sync;

  static const Duration _cacheMaxAge = Duration(days: 7);
  static const Duration _timeout = Duration(seconds: 15);

  /// Quanto si aspetta, al massimo, che il flush immediato confermi la
  /// scrittura. Oltre, la UI mostra "in attesa" e il sync prosegue.
  static const Duration _writeWait = Duration(seconds: 3);

  SupabaseClient get _db => Supabase.instance.client;

  bool get isWeb => kIsWeb;

  // ------------------------------------------------------------------ lettura

  /// Vista completa: dal server se possibile, dalla cache se la rete manca,
  /// in entrambi i casi con la coda applicata sopra.
  ///
  /// Solleva:
  /// - PartialDataException se il server non restituisce tutte le righe;
  /// - RejectedWriteException / DataException per errori non di rete;
  /// - NetworkFailure se la rete manca e non c'è cache (o è scaduta).
  Future<List<Map<String, dynamic>>> getAllRows() async {
    var base = <Map<String, dynamic>>[];
    var fromCache = false;

    try {
      base = await _fetchAllVerified();
      await local.putSnapshot(table, base);
      connection.setTableFromCache(table, false);
    } on NetworkFailure {
      final cached = await local.getSnapshot(table, maxAge: _cacheMaxAge);
      if (cached == null) rethrow;
      base = cached.rows;
      fromCache = true;
      connection.setTableFromCache(table, true);
    }

    final mutazioni = isWeb ? <Mutation>[] : await local.pendingMutations();
    if (mutazioni.isEmpty) return base;

    final vista = applyMutations(
      table: table,
      pkCol: pk,
      snapshot: base,
      mutazioni: mutazioni,
    );
    return _sortByPk(vista);
  }

  Future<List<Map<String, dynamic>>> _fetchAllVerified() {
    return fetchAllPaged(
      table: table,
      pk: pk,
      fetchPage: _fetchPage,
    );
  }

  Future<PageResult> _fetchPage({
    required int from,
    required int to,
    required bool withCount,
  }) {
    return _guard(() async {
      // Vedi §5.4: select() non accetta count; order/range prima di count().
      final base = _db.from(table).select('*').retry(enabled: false);
      if (withCount) {
        final response = await base
            .order(pk, ascending: true)
            .range(from, to)
            .count(CountOption.exact);
        return PageResult(
          rows: response.data.map((r) => Map<String, dynamic>.from(r)).toList(),
          total: response.count,
        );
      }
      final rows = await base.order(pk, ascending: true).range(from, to);
      return PageResult(
        rows: rows.map((r) => Map<String, dynamic>.from(r)).toList(),
        total: null,
      );
    });
  }

  /// Traduce in NetworkFailure SOLO gli errori di rete.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(_timeout);
    } on NetworkFailure {
      rethrow;
    } catch (e) {
      throw classifyError(e);
    }
  }

  // ---------------------------------------------------------------- scrittura

  /// Scrive. Su mobile/desktop: accoda SEMPRE prima, poi tenta l'invio.
  /// La vista locale è già aggiornata in entrambi i casi, perché `getAllRows()`
  /// applica la coda sopra l'istantanea.
  ///
  /// Non solleva per mancanza di rete: la mutazione resta in coda.
  /// Solleva RejectedWriteException solo se il server rifiuta, e in quel caso
  /// la mutazione è già stata marcata `failed` (non persa).
  ///
  /// Su web non esiste coda: o riesce subito, o solleva OfflineWriteException.
  Future<WriteResult> write(Mutation m) async {
    if (isWeb) {
      await _writeNow(m); // nessuna coda: o riesce subito, o fallisce
      return WriteResult(mutationId: m.id, synced: true);
    }

    // 1) Sempre prima sul disco. Da questo momento la modifica non è persa,
    //    anche se l'app viene chiusa immediatamente dopo.
    await local.enqueue(m);

    // 2) Tentativo immediato, rispettando l'ordine FIFO della coda: si chiama
    //    flush(), non un invio diretto della sola mutazione, altrimenti si
    //    salterebbe la coda delle operazioni precedenti sulla stessa tabella.
    //    Si aspetta al massimo _writeWait: l'utente non deve restare bloccato
    //    se la rete è lenta o assente. Se il timeout scade, il flush prosegue
    //    in background e la mutazione resta in coda.
    try {
      await _sync.flush().timeout(_writeWait);
    } on TimeoutException {
      // flush ancora in corso in background: per il chiamante è "in coda"
    }

    // 3) Stato reale della mutazione, letto dal database (unico a saperlo).
    final residua = await local.mutationById(m.id);

    if (residua != null && residua.isFailed) {
      throw RejectedWriteException(
        'Operazione rifiutata dal server: '
        '${residua.ultimoErrore ?? 'errore sconosciuto'}',
        0,
        residua.ultimoErrore ?? '',
      );
    }

    connection.setQueueCounts(
      await local.pendingCount(),
      await local.failedCount(),
    );

    // residua == null  -> rimossa dopo l'invio riuscito
    return WriteResult(mutationId: m.id, synced: residua == null);
  }

  Future<void> _writeNow(Mutation m) async {
    await _guard(() => _send(m));
  }

  /// Invia una singola mutazione al server. Usato dal sync.
  Future<void> push(Mutation m) async {
    await _guard(() => _send(m));
  }

  Future<void> _send(Mutation m) async {
    switch (m.tipo) {
      case TipoMutazione.upsert:
        await _db.from(table).upsert(m.payload, onConflict: pk);
      case TipoMutazione.update:
        await _db.from(table).update(m.payload).eq(pk, m.rigaPk!);
      case TipoMutazione.delete:
        await _db.from(table).delete().eq(pk, m.rigaPk!);
      case TipoMutazione.deleteWhere:
        await _db.from(table).delete().eq(m.filtroCol!, m.filtroVal!);
    }
  }

  List<Map<String, dynamic>> _sortByPk(List<Map<String, dynamic>> rows) {
    rows.sort((a, b) => a[pk].toString().compareTo(b[pk].toString()));
    return rows;
  }
}
```

Note:

- **L'ordine è sempre: disco → tentativo di invio.** Su mobile/desktop `write()` accoda *prima* di
  tentare. Se l'app viene chiusa tra l'accodamento e l'invio, il riavvio riprende la coda (§7.3).
  Invertire l'ordine (provare prima, accodare solo se fallisce) sembra più semplice ma perde la
  scrittura se il processo muore durante la richiesta.
- **Il tentativo immediato passa da `flush()`**, non da un invio diretto della sola mutazione: la coda
  è unica e FIFO, e inviare in mezzo salterebbe le operazioni precedenti sulla stessa tabella.
  Aspetta al massimo `_writeWait` (3 s) solo per poter dare un messaggio preciso alla UI; poi il flush
  prosegue in background.
- `write()` **non** invalida la cache: la vista è già aggiornata perché la coda viene applicata sopra.
  Ciò che va invalidato è il **provider** Riverpod, così la UI rilegge; il provider lo fa già.
- Su web `write()` è sincrona: o riesce immediatamente, o lancia. È il comportamento attuale del web.
- Dopo un push riuscito, la cache contiene ancora il dato vecchio finché non arriva un refetch: il sync
  fa un refetch verificato della tabella appena modificata (§7.4), quindi la finestra è breve e la coda
  è comunque vuota.
- **Al logout** va chiamato `local.clearMutations()`: la coda appartiene all'utente. Va anche deciso se
  bloccare il logout con operazioni pendenti, oppure avvisare. La scelta minima coerente con il resto
  del piano: avvisare ("N operazioni non sincronizzate andranno perse") e procedere solo dopo conferma.
- **C'è una piccola corsa, ed è innocua.** Se `_writeWait` scade, il flush continua in background
  mentre `write()` legge `mutationById`. Può quindi riportare "in coda" una scrittura che viene
  confermata un istante dopo. L'effetto è solo un messaggio leggermente prudente; lo stato globale
  (`ConnectionStatus`) si aggiorna comunque alla fine del flush. Non serve sincronizzare di più: non
  esiste un percorso in cui la UI mostri "salvato" per una scrittura poi rifiutata senza che il
  `catch` o la schermata operazioni pendenti lo dica.

### 6.8 Errori lato UI per le scritture

Su mobile/desktop una scrittura offline **non** fallisce: viene accodata. La UI mostra quindi
"salvato, in attesa di sincronizzazione" e non un errore. Le uniche scritture che falliscono subito
sono quelle **rifiutate dal server** (permessi, vincoli), e per quelle l'eccezione risale al
`try/catch` della schermata (§10.5).

---

## 7. Sincronizzazione

### 7.1 File: `lib/data/store/connection_status.dart`

Stato osservabile, letto dalla UI:

```dart
class ConnectionStatus extends ChangeNotifier {
  bool _offline = false;
  final Set<String> _tablesFromCache = <String>{};
  int _pending = 0;
  int _failed = 0;

  bool get offline => _offline;
  bool get usingCache => _tablesFromCache.isNotEmpty;
  List<String> get tablesFromCache => List.unmodifiable(_tablesFromCache);
  int get pendingCount => _pending;
  int get failedCount => _failed;

  void setOffline(bool value) { /* cambia + notifyListeners */ }
  void setTableFromCache(String table, bool fromCache) { /* add/remove + notify */ }
  void setQueueCounts(int pending, int failed) { /* + notify */ }
}
```

I conteggi li aggiorna il sync alla fine di ogni ciclo (e `TableStore.write()` dopo il tentativo
immediato); il widget non interroga mai il database. Non c'è un `notifyQueueChanged()` separato: chi
cambia la coda è sempre qualcuno che conosce i nuovi conteggi.

### 7.2 File: `lib/data/sync/mutation_sync_service.dart`

Ciclo di invio della coda. Regole:

- **FIFO assoluto**: si invia una mutazione alla volta, in ordine di `seq`.
- **Un errore di rete interrompe il ciclo** (le successive non hanno speranza e l'ordine conta).
- **Un errore temporaneo (5xx/429) interrompe il ciclo** e pianifica un retry con backoff.
- **Un errore definitivo (4xx, vincoli, RLS)** marca la mutazione `failed` e **prosegue** con la
  successiva: un'operazione sbagliata non deve bloccare tutto. La UI mostra le fallite e permette di
  ritentarle o scartarle.
- **Dopo un ciclo con almeno un invio riuscito**, refetch verificato delle tabelle toccate e
  invalidazione dei provider.

```dart
class MutationSyncService {
  MutationSyncService({
    required LocalStore local,
    required Map<String, TableStore> stores,   // 'medici' -> TableStore
    required ConnectionStatus connection,
    required void Function(Set<String> tabelle) onTablesChanged,
  });

  static const Duration _baseRetry = Duration(seconds: 2);
  static const Duration _maxRetry = Duration(seconds: 120);

  Future<void>? _inCorso;      // flush attualmente in esecuzione
  int pendingRetryStep = 0;    // passo del backoff

  /// Svuota la coda. Rientrante: se è già in corso, restituisce il flush
  /// corrente invece di avviarne un secondo. Senza questo, `write()` non
  /// potrebbe "aspettare il proprio" invio senza bloccare la UI fino al
  /// termine di un ciclo lungo.
  Future<void> flush() {
    if (kIsWeb) return Future.value();
    final corrente = _inCorso;
    if (corrente != null) return corrente;

    final futuro = _flushInterno();
    _inCorso = futuro;
    // Il finally di _flushInterno azzera _inCorso; questo aggancio serve a
    // non propagare un errore non gestito dalla Future condivisa.
    futuro.whenComplete(() {
      if (identical(_inCorso, futuro)) _inCorso = null;
    });
    return futuro;
  }

  Future<void> _flushInterno() async {
    final tabelleDaRinfrescare = <String>{};
    try {
      while (true) {
        final coda = await local.pendingMutations();
        if (coda.isEmpty) break;

        final m = coda.first;                 // FIFO
        final store = stores[m.table];
        if (store == null) {
          await local.markFailed(m.id, 'Tabella sconosciuta: ${m.table}');
          continue;
        }

        await local.incrementAttempts(m.id);
        try {
          await store.push(m);
          await local.removeMutation(m.id);
          tabelleDaRinfrescare.add(m.table);
          pendingRetryStep = 0;              // backoff azzerato sull'invio riuscito
        } on NetworkFailure {
          connection.setOffline(true);
          break;                             // riprova quando torna la rete
        } on RetryableFailure {
          _scheduleRetry();
          break;
        } on RejectedWriteException catch (e) {
          final dettaglio = '${e.message} ${e.risposta}'.trim();
          await local.markFailed(m.id, dettaglio);
          // non interrompe: si passa alla successiva
        } on DataException catch (e) {
          await local.markFailed(m.id, e.message);
        }
      }
    } finally {
      final pending = await local.pendingCount();
      final failed = await local.failedCount();
      connection.setQueueCounts(pending, failed);
      if (tabelleDaRinfrescare.isNotEmpty) {
        onTablesChanged(tabelleDaRinfrescare);
      }
    }
  }

  void _scheduleRetry() {
    final secondi = _baseRetry.inSeconds * (1 << pendingRetryStep.clamp(0, 6));
    pendingRetryStep++;
    final attesa = Duration(seconds: secondi).clamp(_baseRetry, _maxRetry);
    Timer(attesa, () {
      flush();
    });
  }
}
```

Due dettagli che il codice sopra deve rispettare, altrimenti il comportamento cambia:

- **`flush()` rientrante.** Senza `_inCorso`, due scritture ravvicinate avvierebbero due cicli che
  leggono la stessa coda: la stessa mutazione verrebbe inviata due volte. È innocuo perché le operazioni
  sono idempotenti (§1.3), ma è traffico inutile e rende i test confusi.
- **Backoff azzerato solo dopo un invio riuscito.** Va fatto dentro il `try`, subito dopo
  `removeMutation`, non a fine ciclo: altrimenti un ciclo che incontra subito un errore di rete
  azzererebbe i tentativi e ritenterebbe a 2 s per sempre.

### 7.3 Quando parte il flush

### 7.3 Quando parte il flush

Quattro trigger, tutti semplici:

1. **Fine di ogni scrittura**: dopo `enqueue`, il chiamante pianifica `flush()` con un micro-task
   (es. `Future.microtask(sync.flush)`). Nessuna attesa nella UI.
2. **Ritorno della rete**: `connectivity_plus` (`onConnectivityChanged`) → `flush()`. Va **mantenuto**
   `connectivity_plus` in `pubspec.yaml` (in una versione precedente lo davamo per rimosso: era
   sbagliato, serve proprio qui).
3. **Riavvio dell'app e ritorno in foreground**: `WidgetsBindingObserver.didChangeAppLifecycleState` →
   `flush()`. La coda è su disco, quindi sopravvive alla chiusura.
4. **Timer di sicurezza** ogni 60 s se `pendingCount > 0`: copre i casi in cui `connectivity_plus`
   non rileva il cambio (es. rete presente ma senza internet).

Nota su `connectivity_plus`: dice se esiste **un'interfaccia di rete attiva**, non se c'è internet. Un
Wi-Fi di albergo senza uscita risulta "connesso". Per questo il trigger 4 esiste: se la rete dichiara
"connesso" ma le richieste falliscono, il timer continua a ritentare. Non serve un ping dedicato: è il
`_guard` di `TableStore` che classifica l'errore e il sync che decide se ritentare.

### 7.4 Rinfresco dopo il flush e invalidazione dei provider

Dopo un flush riuscito, per ogni tabella toccata:

```dart
final rows = await store.getAllRows();   // refetch verificato + nuova istantanea
onTablesChanged({'medici'});              // invalidate dei provider di quella tabella
```

Il secondo passaggio serve perché la cache conteneva il dato **prima** delle mutazioni. Il refetch
verificato la riallinea e garantisce (grazie ai controlli del §5) che l'istantanea sia completa.

Mappa tabella → provider (in `lib/presentation/providers/sync_provider.dart`):

| Tabella | Provider da invalidare |
|---|---|
| `asl` | `aslProvider` |
| `distretti` | `distrettoProvider` |
| `zone` | `zoneProvider` |
| `aree` | `areaProvider` |
| `specializzazioni` | `specializzazioneProvider` |
| `medici` | `mediciProvider` |
| `fasceOrarie` | `fasceOrarieProvider`, `fasceOrarieMedicoProvider` |
| `calendario_appuntamenti` | `calendarioProvider` (o `refreshTriggerProvider`) |
| `appuntamenti`, `storico_appuntamenti` | vedi §10.6 (uso attuale: nessuno) |

Va notato un dettaglio importante: `calendarioProvider` dipende da `fasceOrarieProvider` e
`mediciProvider`, ma **non** è in grado di accorgersi di un cambiamento se non viene invalidato. La
mappa sopra va quindi tenuta completa, oppure `calendarioProvider` deve `ref.watch` un contatore comune
incrementato a ogni rinfresco. La seconda forma è meno soggetta a dimenticanze:

```dart
// in sync_provider.dart
final datiVersionProvider = StateProvider<int>((ref) => 0);
```

e in testa a `calendarioProvider`:

```dart
ref.watch(datiVersionProvider);   // si rigenera quando cambia qualsiasi tabella
```

### 7.4.1 Riepilogo: chi riempie la cache di lettura, quando

La cache di lettura **non si riempie "in background"**: si riempie come effetto collaterale di una
lettura riuscita. Non esiste un prefetch automatico all'avvio, e non deve esistere: le tabelle sono
lette quando una schermata le chiede, esattamente come oggi con Firestore.

| Evento | Effetto sulla cache di lettura |
|---|---|
| Prima apertura di una schermata che chiede la tabella | `getAllRows()` → fetch paginata verificata → `putSnapshot(table, rows)` |
| Seconda apertura della stessa schermata nello stesso avvio | Il provider Riverpod è ancora in cache → nessuna nuova fetch |
| `ref.invalidate(...)` dopo un salvataggio | Nuova fetch → nuova istantanea |
| Flush riuscito di una mutazione | Refetch verificato della tabella toccata → istantanea riallineata (§7.4) |
| Evento Realtime da un altro dispositivo | Refetch con debounce 400 ms → istantanea aggiornata (§7.5) |
| Lettura fallita per rete assente | La cache **si legge**, non si scrive; le tabelle da cache sono segnalate in UI |
| Lettura fallita per errore del server | La cache **non si usa**: l'eccezione risale |
| Mutazione accodata, invio non ancora riuscito | La cache **non cambia**: la modifica si vede solo perché `applyMutations` la sovrappone in lettura |

L'ultima riga è la risposta alla domanda "la cache di scrittura viene cancellata?": **non esiste una
cache di scrittura separata da cancellare**. Esistono due cose distinte:

- la **cache di lettura** (`cache`), che contiene solo dati confermati dal server e viene
  **sovrascritta** (non "cancellata") a ogni lettura riuscita;
- la **coda** (`mutazioni`), da cui una riga **sparisce** solo quando l'invio è riuscito o quando
  l'utente la scarta.

E dopo un flush riuscito, cosa succede alla cache? **Resta quella vecchia finché il refetch del §7.4 non
la sostituisce.** Non c'è un momento in cui la cache contiene la modifica ottimistica: la modifica vive
solo nella coda, e la vista la compone in lettura. Se il refetch post-flush fallisse per rete (raro:
il flush è appena riuscito), la cache resterebbe indietro di un ciclo, ma il successivo accesso alla
schermata la riallinea. La coda è vuota, quindi non c'è niente in sospeso: è solo un dato un po'
vecchio, e la UI lo sa perché `ConnectionStatus` ha il flag offline.

### 7.5 File: `lib/data/sync/realtime_sync.dart`

Aggiornamenti in tempo reale quando la linea c'è. `postgres_changes` consegna insert/update/delete; non
si applica l'evento alla riga locale (sarebbe una seconda logica di merge da mantenere), ma si fa un
**refetch verificato** della tabella con un debounce. Con tabelle di centinaia di righe il costo è
trascurabile, e la coerenza è garantita dai controlli del §5.

```dart
class RealtimeSync {
  RealtimeSync({
    required List<String> tables,
    required Map<String, TableStore> stores,
    required void Function(Set<String> tabelle) onTablesChanged,
    this.debounce = const Duration(milliseconds: 400),
  });

  final List<RealtimeChannel> _channels = [];
  final Map<String, Timer> _timers = {};

  void start() {
    for (final table in tables) {
      final channel = Supabase.instance.client
          .channel('realtime:$table')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            callback: (_) => _scheduleRefresh(table),
          )
          .subscribe();
      _channels.add(channel);
    }
  }

  void _scheduleRefresh(String table) {
    _timers[table]?.cancel();
    _timers[table] = Timer(debounce, () async {
      try {
        await stores[table]!.getAllRows(); // verifica + aggiorna istantanea
        onTablesChanged({table});
      } on NetworkFailure {
        // caduta di rete durante il refetch: la cache resta valida
      }
    });
  }

  Future<void> stop() async {
    for (final t in _timers.values) {
      t.cancel();
    }
    for (final c in _channels) {
      await c.unsubscribe();
    }
  }
}
```

Considerazioni:

- Realtime serve per vedere **le modifiche fatte da altri dispositivi**. Le nostre passano già dalla
  coda e dal refetch post-flush: l'evento che arriva è ridondante ma innocuo.
- Se Realtime non è raggiungibile (piano gratuito, rete assente, publication non configurata), **non
  succede nulla di grave**: l'app funziona con letture su richiesta e coda. Il realtime è un
  miglioramento, non un requisito di correttezza. Va scritto nel README, perché è una differenza
  rispetto a Firestore.
- Non si usa Realtime per le tabelle che l'app legge interamente in ogni caso: il beneficio sarebbe solo
  di anticipare un refetch che avviene già all'apertura della schermata.

### 7.6 Web

- Nessuna cache e nessuna coda: `EphemeralStore`, `TableStore.isWeb` → scrittura immediata.
- Realtime funziona anche su web: le modifiche degli altri dispositivi si vedono.
- Offline: letture e scritture falliscono con messaggio esplicito, come oggi.

---

## 8. File: creare, modificare, eliminare

### 8.1 Dipendenze

```bash
flutter pub add supabase_flutter sqflite sqflite_common_ffi http path
flutter pub remove firebase_core firebase_auth cloud_firestore
```

| Pacchetto | Serve per |
|---|---|
| `supabase_flutter` | PostgREST, Auth, Realtime |
| `sqflite` | SQLite su Android, iOS, macOS |
| `sqflite_common_ffi` | SQLite su Windows e Linux |
| `path` | `join()` del percorso del database |
| `http` | riconoscere `ClientException` come errore di rete |
| `connectivity_plus` | **resta** (già presente): trigger di flush al ritorno della rete |
| `uuid` | **resta**: id client-side (già usato) |
| `path_provider` | **resta**: export Excel |
| `shared_preferences` | **si rimuove**: era usata solo dallo stub di coda |

`shared_preferences` si poteva tenere per la coda, ma la coda deve essere **ordinata e transazionale**:
è il caso d'uso sbagliato per un key-value. SQLite è già lì. Va rimosso dal `pubspec.yaml` diretto, ma
**resta nell'albero delle dipendenze** come dipendenza transitiva di `supabase_flutter` (2.18.3 la
richiede con `^2.5.5`): non è un problema, semplicemente non è più codice nostro.

### 8.1.1 Vincoli di versione da verificare al momento dell'installazione

Verificato su pub.dev mentre si scriveva il piano (22/11/2026):

| Pacchetto | Versione | Vincolo SDK | Compatibile con Dart 3.11 (Flutter 3.41.2)? |
|---|---|---|---|
| `supabase_flutter` | 2.18.3 | `>=3.9.0 <4.0.0` | ✅ |
| `postgrest` (fissato) | 2.9.1 | `>=3.9.0 <4.0.0` | ✅ |
| `sqflite` | 2.4.3+ | `^3.12.0` + Flutter `>=3.44.0` | ❌ → resta a **2.4.2+1** (`^3.10.0`) |
| `sqflite_common_ffi` | 2.4.7 | `^3.12.0` | ❌ → resta a **2.4.0+3** (`^3.10.0`) |
| `sqflite_common` (transitiva) | 2.5.9+ | `^3.12.0` | ❌ → resta a **2.5.7** (`^3.10.0`) |
| `connectivity_plus` | 7.3.2 | `>=3.2.0` | ✅ |

Il progetto ha `sdk: ^3.11.0`. Le ultime versioni di `sqflite`/`sqflite_common_ffi` richiedono Dart
3.12, quindi `flutter pub add` sceglierà automaticamente le ultime **compatibili** (2.4.2+1 e
2.4.0+3). È corretto, ma conviene fissarle esplicitamente nel `pubspec.yaml` per non ritrovarsi un
progetto che non compila dopo un `pub upgrade` su una macchina con SDK diverso:

```yaml
dependencies:
  sqflite: 2.4.2+1
  sqflite_common_ffi: 2.4.0+3
```

Alternativa: aggiornare Flutter alla 3.44+ (Dart 3.12) prima di iniziare la fase 3. Va deciso **prima**,
perché cambia l'ambiente di sviluppo, non il codice.

**Decisione (2026-11-23): pinnare.** L'ambiente resta Flutter 3.41.2 / Dart 3.11; nel `pubspec.yaml`
si fissano `sqflite: 2.4.2+1` e `sqflite_common_ffi: 2.4.0+3` (senza `^`, così un `pub upgrade` su
un'altra macchina non le porta a versioni che richiedono Dart 3.12). Nessun aggiornamento di Flutter.

Nota: `sqflite` 2.4.2+1 include `sqflite_common` `>=2.5.6+1`, che a sua volta è compatibile con Dart
3.10; il resolver sceglierà 2.5.7. Non serve dichiararlo a mano.

### 8.2 Nuovi file

| File | Contenuto |
|---|---|
| `lib/core/config/supabase_config.dart` | `url`/`anonKey` da `--dart-define` |
| `lib/core/providers/supabase_provider.dart` | init Supabase |
| `lib/data/remote/data_errors.dart` | eccezioni tipizzate + `classifyError` |
| `lib/data/remote/paged_fetch.dart` | `fetchAllPaged`, `PageResult`, `PageFetcher` |
| `lib/data/local/mutation.dart` | `Mutation`, `TipoMutazione` |
| `lib/data/local/local_store.dart` | `LocalStore`, `CachedRows`, `EphemeralStore` |
| `lib/data/local/sqlite_store.dart` | implementazione SQLite |
| `lib/data/local/store_factory.dart` (+ `_stub`, `_io`) | scelta piattaforma |
| `lib/data/store/row_view.dart` | `applyMutations` |
| `lib/data/store/table_store.dart` | per-tabella: letture verificate, coda, push |
| `lib/data/store/connection_status.dart` | stato offline / tabelle da cache / conteggi |
| `lib/data/sync/mutation_sync_service.dart` | flush FIFO |
| `lib/data/sync/realtime_sync.dart` | `postgres_changes` |
| `lib/data/providers/local_store_provider.dart` | `localStoreProvider` |
| `lib/presentation/providers/sync_provider.dart` | `connectionStatusProvider`, `datiVersionProvider`, avvio sync |
| `lib/data/repositories/remote/supabase_*.dart` (10) | vedi §8.3 |

`supabase_config.dart`:

```dart
class SupabaseConfig {
  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
}
```

`supabase_provider.dart`:

```dart
final supabaseInitializationProvider = FutureProvider<void>((ref) async {
  if (!SupabaseConfig.isConfigured) {
    throw Exception(
      'Supabase non configurato: mancano SUPABASE_URL / SUPABASE_ANON_KEY. '
      'Avviare con --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...',
    );
  }
  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
  );
});
```

La `anonKey` è pubblica per design: la sicurezza sta nelle policy RLS. **Mai** la `service_role` nell'app.

Scelta di piattaforma (`store_factory.dart`, conditional import standard di Dart):

```dart
import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/store_factory_stub.dart'
    if (dart.library.io) 'package:informatoreMS20/data/local/store_factory_io.dart'
    as platform;

LocalStore createLocalStore() => platform.createPlatformStore();
```

`store_factory_stub.dart` (web) → `return EphemeralStore();`

`store_factory_io.dart` (mobile/desktop):

```dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:informatoreMS20/data/local/local_store.dart';
import 'package:informatoreMS20/data/local/sqlite_store.dart';

LocalStore createPlatformStore() {
  final isFfi = defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux;
  if (isFfi) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Percorso stabile su desktop. Senza questo, sqflite_common_ffi usa
    // <cwd>/.dart_tool/sqflite_common_ffi/databases (verificato nel sorgente),
    // quindi cache e coda cambierebbero posizione al variare della directory
    // di avvio. Su mobile/macOS il default di sqflite è già la cartella dati
    // dell'app e va bene così.
    databaseFactory.setDatabasesPathOrNull(
      p.join(_desktopDataDir(), 'informatoreMS20'),
    );
  }
  return SqliteStore();
}

/// Cartella dati utente su Windows/Linux.
String _desktopDataDir() {
  final env = Platform.environment;
  if (Platform.isWindows) {
    final appData = env['APPDATA'];
    if (appData != null && appData.isNotEmpty) return appData;
  } else {
    final xdg = env['XDG_DATA_HOME'];
    if (xdg != null && xdg.isNotEmpty) return xdg;
    final home = env['HOME'];
    if (home != null && home.isNotEmpty) return p.join(home, '.local', 'share');
  }
  // Ripiego: directory corrente. Meglio un percorso prevedibile che un crash.
  return Directory.current.path;
}
```

`path_provider` non serve qui: `getApplicationSupportDirectory()` farebbe la stessa cosa, ma richiede
un canale di piattaforma che su Linux dipende da `xdg`; leggere le variabili d'ambiente è più diretto e
non introduce un canale nativo aggiuntivo. Se si preferisce `path_provider` (già in `pubspec.yaml`), la
funzione diventa `await getApplicationSupportDirectory()` e `createPlatformStore` diventa `async`: va
deciso una volta, non entrambe.

Nota su `setDatabasesPathOrNull`: è un metodo **sincrono** della factory interattiva; su
`databaseFactoryFfi` è disponibile. Va chiamato **prima** della prima `openDatabase()`, cioè in
`createPlatformStore()`, non dentro `SqliteStore._open()`.

### 8.3 I 10 repository Supabase

I repository diventano sottili: solo conversioni JSON ↔ modello.

```dart
class SupabaseMedicoRepository implements MedicoRepository {
  SupabaseMedicoRepository(this._store);
  final TableStore _store;

  @override
  Future<List<Medico>> getAll() async {
    final rows = await _store.getAllRows();
    return rows.map(Medico.fromJson).toList();
  }

  @override
  Future<WriteResult> save(Medico medico) {
    return _store.write(
      Mutation.upsert(_store.table, _store.pk, medico.toJson()),
    );
  }

  @override
  Future<WriteResult> delete(String id) {
    return _store.write(
      Mutation.delete(_store.table, _store.pk, id),
    );
  }
}
```

Il tipo di ritorno `WriteResult` si propaga nei contratti dei repository
(`MedicoRepository.save`, `delete`, …). Il piano di migrazione originale prevedeva `Future<void>`: il
cambio è necessario perché la UI deve poter distinguere "confermato dal server" da "in coda", e perché
il `try/catch` deve poter ricevere `RejectedWriteException`. I `use case` esistenti che fanno
`await repo.save(...)` continuano a compilare senza modifiche: il valore di ritorno viene scartato.

| File | Tabella / PK | Note |
|---|---|---|
| `supabase_asl_repository.dart` | `asl` / `codice` | `upsert` con PK `codice`; ordinamento per `codice` |
| `supabase_distretto_repository.dart` | `distretti` / `codice` | `getByAsl`: filtro in memoria |
| `supabase_zona_repository.dart` | `zone` / `id` | contratto esteso con `save`/`delete` |
| `supabase_specializzazione_repository.dart` | `specializzazioni` / `id` | contratto esteso con `save`/`update`/`delete` |
| `supabase_area_repository.dart` | `aree` / `id` | mappa `{'id': area.id, 'Area': area.nome}` come oggi |
| `supabase_medico_repository.dart` | `medici` / `id` | — |
| `supabase_fascia_oraria_repository.dart` | `fasceOrarie` / `id` | filtro `!deleted` e sort in memoria; soft-delete = `Mutation.update(id, {'deleted': true})`; `deleteByMedicoId` = `Mutation.deleteWhere` |
| `supabase_calendario_repository.dart` | `calendario_appuntamenti` / `id` | `updateStato` = `Mutation.update(id, {'stato': stato.name})` |
| `supabase_appuntamento_repository.dart` | `appuntamenti` / `id` | usato solo dai use case non collegati (§10.6) |
| `supabase_storico_repository.dart` | `storico_appuntamenti` / `id` | idem |

Estensioni ai contratti:

```dart
abstract class ZonaRepository {
  Future<List<Zona>> getAll();
  Future<void> save(Zona zona);
  Future<void> delete(String id);
}

abstract class SpecializzazioneRepository {
  Future<List<Specializzazione>> getAll();
  Future<void> save(Specializzazione s);
  Future<void> update(Specializzazione s);
  Future<void> delete(String id);
}
```

**Id delle nuove fasce**: Firestore generava l'id con `doc()`; Supabase no. In
`SupabaseFasciaOrariaRepository.save()` se `fascia.id == null` si genera `const Uuid().v4()`. Lo stesso
vale per qualsiasi tabella con PK testuale e id non assegnato dall'UI.

### 8.4 File da eliminare (Firebase e stub inutili)

| File | Motivo |
|---|---|
| `lib/core/firebase_options.dart` | configurazione Firebase |
| `lib/core/providers/firebase_provider.dart` | sostituito da `supabase_provider.dart` |
| `lib/data/repositories/remote/firebase_*.dart` (10) | sostituiti |
| `lib/data/seeds/firebase_seed.dart` | seed Firestore |
| `lib/data/seed_provider.dart` | **dead code**: `seedDatabaseProvider` non è referenziato da nessuna schermata |
| `lib/core/models/pending_operation.dart` | sostituito da `Mutation` |
| `lib/data/services/pending_operations_service.dart` | sostituito da `SqliteStore` |
| `lib/data/services/sync_service.dart` | sostituito da `MutationSyncService` |
| `lib/presentation/providers/connectivity_provider.dart` | sostituito da `ConnectionStatus` + `connectivity_plus` usato dal sync |
| `firebase.json` | configurazione Firebase |
| `android/app/google-services.json` | credenziali Firebase |
| `test/widget_test.dart` | test template del contatore: `flutter test` fallisce già oggi |

Modifiche a file esistenti:

| File | Modifica |
|---|---|
| `android/app/build.gradle.kts` | rimuovere `id("com.google.gms.google-services")` (riga 4) |
| `android/settings.gradle.kts` | rimuovere la riga del plugin Google Services (riga 24) |
| `web/index.html` | rimuovere i 3 `<script>` Firebase (righe 44-46) e il blocco `firebaseConfig` / `firebase.initializeApp` (righe 48-57) |
| `macos/`, `windows/`, `linux/` registrant | **non toccare**: si rigenerano con `flutter pub get` / build |
| `main.dart` | init Supabase; avvio di `MutationSyncService` e `RealtimeSync` dopo l'autenticazione; messaggio `'Errore inizializzazione Supabase'` |

### 8.5 Provider di presentazione

| File | Modifica |
|---|---|
| `medici_provider.dart` | repository → `Supabase*Repository` costruiti sul `TableStore`; **eliminare** `_WebMedicoRepository` e `_WebFasciaOrariaRepository` (il web ora è gestito da `TableStore`) |
| `calendario_provider.dart` | idem; eliminare `_WebCalendarioRepository`; **correggere la riga 118** (§10.1); `ref.watch(datiVersionProvider)` in testa |
| `asl_provider.dart` | eliminare `_WebAslRepository`; `salvaAslProvider`/`eliminaAslProvider` passano dal repository (oggi `FirebaseFirestore.instance`, righe 59 e 71) |
| `distretto_provider.dart` | idem (righe 76, 89). Mantenere il comportamento attuale: `salvaDistrettoProvider` salva solo `codice`, `descrizione`, `codiceAsl` |
| `zone_provider.dart` | idem (righe 51, 63) |
| `area_provider.dart` | idem (righe 78, 87) |
| `specializzazione_provider.dart` | idem (righe 47, 58, 77); mantenere il comportamento attuale: il salvataggio scrive **solo** `nome` |
| `auth_provider.dart` | `FirebaseAuth` → `Supabase.instance.client.auth`; `AuthStatus` invariato |
| `login_screen.dart` | `FirebaseAuthException` → `AuthException`; codici: `anonymous_provider_disabled`, `invalid_credentials`, `over_request_rate_limit`, `user_banned` |
| `home_screen.dart` | banner stato connessione/coda (§9) |

Regola guida: **non introdurre miglioramenti** oltre a quelli elencati. Mantenere le stesse colonne
salvate dai `salva*Provider` anche dove oggi sono parziali.

### 8.6 Deadline code non-Firebase

Questi non sono legati a Firebase ma non hanno chiamanti. Vanno decisi consapevolmente:

| File | Situazione |
|---|---|
| `lib/data/repositories/appuntamento_repository.dart` + impl | usato solo da `RegistraEsitoUseCase` |
| `lib/data/repositories/storico_repository.dart` + impl | usato solo da `RegistraEsitoUseCase` / `SpostaAppuntamentoUseCase` |
| `lib/domain/usecases/registra_esito_usecase.dart` | mai istanziato nell'app |
| `lib/domain/usecases/sposta_appuntamento_usecase.dart` | mai istanziato nell'app |
| `lib/domain/usecases/genera_calendario_usecase.dart` | mai istanziato: il calendario usa `CalendarScheduler` direttamente (`calendario_provider.dart:136`) |

Raccomandazione: **eliminarli** insieme alle tabelle `appuntamenti` e `storico_appuntamenti` se non si
prevede di collegarli. In alternativa, l'implementazione Supabase va comunque fatta per non lasciare
import Firebase a metà. Da decidere prima della fase 3.

**Decisione (2026-11-23): eliminarli.** Si rimuovono i due repository (contratto + implementazione),
i due modelli `Appuntamento`/`StoricoAppuntamento`, i tre use case, e le tabelle `appuntamenti` e
`storico_appuntamenti` dallo schema. Conseguenze:

- la fase 4 scende da 10 a **8** repository Supabase;
- `create_tables.py` e `migrate_data.py` vanno ripuliti delle due tabelle (e `migrate_data.py`
  smette di importarle da Firestore);
- `esporta_appuntamenti_usecase.dart` **resta**: è l'export Excel, usato dalle schermate.

L'ordine conta: le tabelle vanno rimosse **dopo** che l'app non le referenzia più, altrimenti
`flutter analyze` fallisce a metà migrazione. Va quindi in fase 9 (pulizia), non in fase 4.

---

## 9. Stato in UI: offline, coda, operazioni fallite

Senza questa parte l'utente non sa cosa sta succedendo, ed è il difetto che più facilmente si
attribuisce al software.

### 9.1 Banner principale (in `home_screen.dart`, sotto l'`AppBar`)

| Condizione | Messaggio | Colore |
|---|---|---|
| `offline && pendingCount == 0` | "Offline: stai vedendo gli ultimi dati disponibili." | neutro |
| `pendingCount > 0` | "N operazioni in attesa di sincronizzazione." | informativo |
| `offline && pendingCount > 0` | "Offline: N operazioni in attesa. Verranno inviate al ritorno della rete." | avviso |
| `failedCount > 0` | "N operazioni non sincronizzate. Tocca per rivederle." | errore, tappabile |

Il banner non è un `MaterialBanner` persistente: un widget in cima al `body`, così non sposta il layout
e si aggiorna senza azioni di dismiss.

### 9.2 Schermata operazioni non sincronizzate

`lib/presentation/screens/operazioni_pendenti_screen.dart`, raggiungibile dal banner. Mostra:

- tabella, tipo di operazione, riepilogo (es. "Medico ACME RICCARDO — modifica"), timestamp;
- per le fallite, `ultimo_errore` in chiaro e il numero di tentativi;
- azioni: **Riprova** (`requeueFailed` + `flush`) e **Scarta** con conferma (`removeMutation`).

Lo "Scarta" va sempre chiesto con una conferma esplicita: è l'unico punto in cui una modifica viene
persa per scelta dell'utente.

### 9.3 Indicatore leggero nelle schermate di modifica

Il repository restituisce `WriteResult`: `synced == true` significa che il server ha già confermato (o
che è web), `false` che è in coda. Il messaggio si basa **su quello**, non su `pendingCount` globale:
con altre operazioni già in coda, `pendingCount` sarebbe > 0 anche se questa scrittura è appena passata.

```dart
// nel try, dopo il salvataggio
final result = await ref.read(salvaMedicoProvider)(nuovoMedico);
ScaffoldMessenger.of(context).showSnackBar(
  SnackBar(
    content: Text(result.synced
        ? 'Salvataggio completato'
        : 'Salvato. In attesa di connessione per sincronizzare.'),
  ),
);
```

Su web `synced` è sempre `true` e il messaggio è quello di oggi. Se il server rifiuta, il repository
solleva `RejectedWriteException`: il `catch` del §10.5 lo mostra in rosso.

Perché il repository restituisce qualcosa: oggi `salvaMedicoProvider` è
`Future<void> Function(Medico)`. Il tipo diventa `Future<WriteResult> Function(Medico)`. È una modifica
all'API dei provider, ma solo **in aggiunta** al valore di ritorno: le schermate che ignorano il
risultato continuano a compilare (`await` su una `Future<WriteResult>` è legittimo e il valore si
scarta). Nessun chiamante esistente va riscritto per forza; vanno aggiornati solo quelli che mostrano
il messaggio.

---

## 10. Niente fallimenti silenziosi: correzioni richieste

Questa sezione è parte del lavoro, non un "nice to have". I punti sotto sono **letture parziali o default
arbitrari che oggi non producono alcun errore** e che, con latenza HTTP e cache, si presenterebbero più
spesso.

### 10.1 Scheduler che gira su fasce vuote — correzione obbligatoria

`lib/presentation/providers/calendario_provider.dart:118`

```dart
final allFasce = ref.watch(fasceOrarieProvider).valueOrNull ?? const <FasciaOraria>[];
```

Se le fasce sono ancora in caricamento (o in errore), lo scheduler riceve una lista vuota:
`fasceUtilizzabili.isEmpty → continue` (`calendar_scheduler.dart:200`) per ogni medico. Risultato:
calendario senza proposte, nessun errore. Con Firestore la lettura dalla cache era immediata, quindi il
problema era raro; con una fetch HTTP paginata diventa frequente.

```dart
// correzione
final allFasce = await ref.watch(fasceOrarieProvider.future);
```

Se le fasce non arrivano, `calendarioProvider` va in `error` e la schermata lo mostra.

### 10.2 `?? []` su dati necessari al calcolo

| File | Riga | Correzione |
|---|---|---|
| `calendario_provider.dart` | 118 | `await ref.watch(fasceOrarieProvider.future)` |
| `prossimi_appuntamenti_screen.dart` | 58 | costruire l'export nel ramo `data:` di `calendarioAsync` |
| `asl_screen.dart` | 32 | se `!hasValue` mostrare errore invece di esportare una lista vuota |
| `distretti_screen.dart` | 43 | idem |
| `calendario_mese_screen.dart` | 528 | mostrare l'errore del `fasceAsync`, non una lista vuota |
| `appuntamenti_concordati_screen.dart` | 640 | idem |

Le mappe derivate in `medici_provider.dart:189, 200, 213, 224, 235` (`fasciaByIdProvider`,
`areaPerMedicoMapProvider`, `zonaPerMedicoProvider`, `fasciaPrincipaleProvider`,
`distrettoPerMedicoProvider`) restituiscono `{}` durante il caricamento. Non cambiano tipo (sono
sincrone e usate nel build), ma **la schermata che le usa deve stare nel ramo `data:` di
`fasceOrarieProvider`**: una mappa vuota usata per filtrare seleziona zero medici senza avvisare.

### 10.3 Parser che sostituisce valori — correzione richiesta

`lib/core/models/fascia_oraria.dart:159` e `:181`:

```dart
} catch (_) {
  giorni = null;          // riga 159
}
...
} catch (_) {
  distrettoIdValue = 1;   // riga 181
}
```

- `giorniSettimana` non valido → `null` → `isValidaPer()` restituisce false → **il medico non riceve
  mai**, in silenzio. Correzione: `FormatException` con id della fascia e valore letto.
- `distrettoId` non valido → distretto `1` arbitrario. Correzione: eccezione (il fallback legacy
  `idDistretto` resta, ma il valore illeggibile non diventa `1`).

Eccezione alla regola "modelli invariati": qui il modello **deve** cambiare, perché è esattamente il tipo
di default silenzioso da eliminare.

### 10.4 Scheduler: fascia fittizia di ripiego

`lib/domain/scheduler/calendar_scheduler.dart:245-247`

```dart
final fasciaUtilizzata = fasceUtilizzabili.firstWhere(
    (f) => f.nr == slotResult.fasciaIndice + 1,
    orElse: () => ... _fasciaVuota);
```

Se la numerazione `nr` non è coerente, si genera un appuntamento con `fasciaOrariaId = ''` e durata
default. Correzione: `DataException` con `medicoId` e i valori `nr` trovati.

### 10.5 Errori di scrittura nelle schermate

`medico_edit_screen.dart:1019-1045` (`_salva`) non ha `try/catch` e mostra sempre "Salvataggio
completato". Con la coda il caso offline non si presenta, ma un **rifiuto del server** sì.

```dart
Future<void> _salva() async {
  if (!_formKey.currentState!.validate()) return;
  try {
    ... // accoda i salvataggi
    _completaSalvataggio();
  } on DataException catch (e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(e.message),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }
}
```

Va applicata a **tutti** i punti che chiamano un `salva*Provider`/`elimina*Provider`:

```bash
grep -rn "salva[A-Z]\|elimina[A-Z]\|\.save(\|\.delete(" lib/presentation/screens
```

Le schermate dell'anagrafica (ASL, distretti, zone, aree, specializzazioni) oggi chiamano
`FirebaseFirestore.instance` direttamente e non gestiscono errori: prima si spostano dietro i repository
(§8.5), poi si avvolgono in `try/catch`.

### 10.6 Verifica dei conteggi in debug

In `kDebugMode`, dopo ogni `getAllRows()`, confronto con il conteggio server:

```dart
final expected = await store.countAll();   // select count(*) head:true
if (rows.length != expected) {
  debugPrint('ATTENZIONE: $tabella attesa $expected righe, lette ${rows.length}');
}
```

Rende visibile subito un `max-rows` mal configurato o una tabella in crescita oltre la dimensione di
pagina.

---

## 11. Script Python

### 11.1 Nuovo client

`scripts/supabase_client.py` con la stessa API pubblica di `firebase_client.py` (`get_all`,
`wipe_tables`, `upsert_batch`, `insert_asl`, `insert_distretti`, `insert_zone`, `insert_medici_batch`,
`insert_fasce_batch`), implementata con `psycopg` e riusando `scripts/supabase/config.py`
(`get_connection()`).

Gli script **non** passano da PostgREST: **non** hanno il limite di 1000 righe. Il limite riguarda solo
l'app.

### 11.2 Entry point

| File | Intervento |
|---|---|
| `import_excel.py` | `from firebase_client import FirebaseClient` → `from supabase_client import SupabaseClient`; resto identico |
| `export_excel.py` | idem |
| `crea_aree_e_aggiorna_fasce.py` | rimuovere `firebase_admin`; usare il nuovo client |
| `export_informatorems_aree.py` | idem |
| `excel_parser.py`, `excel_format.py`, `excel_time_utils.py`, `cluster_areas.py`, `geocode_excel.py`, `phone_extractor.py` | **invariati** (nessun riferimento Firebase) |
| `firebase_client.py` | **eliminare** dopo il porting degli entry point |
| `requirements.txt` | rimuovere `firebase-admin`; aggiungere `psycopg[binary]`, `python-dotenv` |
| `README.md` | aggiornare: `SUPABASE_DB_URL` solo in `.env` locale |

### 11.3 Migrazione dati

Già completata. `scripts/supabase/migrate_data.py` resta **solo** finché l'app non è validata su
Supabase, perché è l'unico strumento che rilegge Firestore. Al termine si elimina insieme a
`scripts/serviceAccountKey.json` e a `firebase-admin` da `scripts/supabase/requirements.txt`.

### 11.4 Nota di sicurezza (fuori perimetro)

`scripts/dashboard.py` contiene credenziali MySQL in chiaro nel sorgente. Non riguarda la migrazione,
ma va spostato su variabili d'ambiente e la password va ruotata: il file è nel repository.

---

## 12. Conflitti e limiti del modello

Da leggere prima di dire "è identico a Firestore". È identico nel comportamento quotidiano, non in ogni
dettaglio estremo.

### 12.1 Last-write-wins per riga, come oggi

Con il codice attuale ogni salvataggio è un `set()` completo del documento: chi scrive per ultimo vince
sul documento intero. Il modello con `upsert` della riga completa ha la stessa semantica.

Le due differenze:

1. **Grana**: Firestore decide il vincitore per documento; qui per riga. Con le tabelle attuali è lo
   stesso oggetto, quindi non cambia nulla.
2. **Ordine d'arrivo**: Firestore ha un timestamp server e un ordinamento interno; qui vince chi arriva
   per ultimo al database. Con utenti che lavorano in contemporanea sullo stesso medico, il risultato è
   equivalente, ma è bene saperlo.

Se in futuro servisse "aggiorna solo il campo X" concorrente, `update` parziale è già supportato
(`Mutation.update` con payload ridotto): due dispositivi che modificano campi diversi non si
sovrascrivono.

### 12.2 Il caso "modifica su un altro device mentre sono offline"

Sequenza: telefono offline modifica il medico M; nel frattempo il PC modifica lo stesso M; il telefono
torna online e invia la sua `upsert` completa, sovrascrivendo la modifica del PC.

È lo stesso comportamento di Firestore. Se non va bene, le alternative sono: `update` parziale sui soli
campi modificati (richiede di tracciare i campi toccati nel form) oppure una verifica di versione
(`where id=? and updated_at=?`). Entrambe sono **fuori perimetro** per questo piano: prima si migra con
parità di comportamento, poi si valuta.

### 12.3 Cosa Firestore fa e noi non facciamo

| Firestore | Qui |
|---|---|
| Mergefine-grained a livello di campo con `FieldValue.serverTimestamp` | non usato dal progetto |
| Transazioni e batch atomici | non usati dal progetto |
| Risoluzione automatica dei conflitti con history | non esiste; solo last-write-wins |
| Persistenza offline per query **parziali** (`.where(...).limit(...)` offline) | le query sono sempre "tutta la tabella", quindi non serve |
| Listeners su query | Realtime per tabella + refetch |

Nessuno degli elementi della colonna sinistra è usato nel codice attuale: la parità è reale per questo
progetto.

### 12.4 Limiti da conoscere

| Limite | Effetto | Mitigazione |
|---|---|---|
| La coda è FIFO per tabella, non per riga | una mutazione fallita in testa non blocca: viene marcata `failed` e si prosegue | schermata delle fallite |
| La vista locale nella prima esecuzione offline è vuota | nessuna istantanea: la schermata mostra errore | normale: la prima apertura richiede rete, come il primo login |
| Scritture in coda non visibili ad altri dispositivi | il PC non vede le modifiche finché il telefono non sincronizza | inevitabile: sono davvero non inviate |
| Realtime non garantisce il 100% degli eventi | può perdere un evento su riconnessione | il refetch verificato all'apertura schermata e il timer di sicurezza compensano |
| Free tier: pausa per inattività | l'app non si collega | keep-alive o piano a pagamento prima del rilascio |
| Dimensione del database locale | cresce con lo storico del calendario | 7 giorni di scadenza sulla cache; la coda si svuota da sola; pulizia periodica opzionale |

---

## 13. Fasi

1. **Dipendenze e init** — `pubspec.yaml`, `supabase_config.dart`, `supabase_provider.dart`, `main.dart`.
2. **Primitive locali** — `data_errors.dart`, `paged_fetch.dart`, `mutation.dart`, `local_store.dart`,
   `sqlite_store.dart`, factory. Test di `fetchAllPaged` e `applyMutations` **prima** di proseguire:
   sono le due funzioni in cui un errore costa caro.
3. **TableStore** — letture verificate, cache, `write()` con accodamento + tentativo immediato,
   `ConnectionStatus`. A questo punto si può testare il ciclo completo offline→online senza UI.
4. **Repository** — gli **8** `Supabase*Repository` (con `WriteResult`); estendere i contratti. Il dead
   code del §8.6 si elimina in fase 9, non qui (l'ordine è vincolato).
5. **Provider** — sostituzione istanze, rimozione wrapper `_Web*`, spostamento dei CRUD diretti dietro i
   repository, `auth_provider`, `login_screen`.
6. **Sync** — `MutationSyncService` (rientrante), `RealtimeSync`, trigger (connectivity, lifecycle,
   timer), invalidazione provider.
7. **UI di stato** — banner, schermata operazioni pendenti, messaggi basati su `WriteResult`.
8. **Correzioni anti-silenzio** — §10.1-§10.6.
9. **Pulizia Firebase** — §8.4: file Dart, `firebase.json`, `google-services.json`, Gradle,
   `web/index.html`, `flutter pub get`. Include la rimozione del dead code del §8.6 (2 repository,
   2 modelli, 3 use case) e delle tabelle `appuntamenti`/`storico_appuntamenti`.
10. **Script** — `supabase_client.py` e i quattro entry point.
11. **Verifica** — §14.
12. **Chiusura** — eliminare `migrate_data.py`, `serviceAccountKey.json`, `firebase-admin`; aggiornare
    `CLAUDE.md` (architettura, comandi, pattern) e `scripts/README.md`.

---

## 14. Verifica

### 14.1 Automatica

```bash
flutter pub get
flutter analyze
flutter test
flutter build web      # conferma che sqflite/ffi non entrano nella build web
```

Test da scrivere (senza mock framework):

- `test/data/paged_fetch_test.dart`
  - 3 pagine da 100 su totale 250 → 250 righe;
  - server che dichiara 250 e si ferma a 150 → `PartialDataException`;
  - server che ignora `max-rows` → il ciclo termina comunque per conteggio;
  - due pagine con la stessa PK → `DataException`;
  - pagine in ordine instabile → PK duplicata rilevata.
- `test/data/apply_mutations_test.dart`
  - upsert nuovo → riga aggiunta; upsert esistente → riga sostituita;
  - update parziale → solo i campi indicati cambiano;
  - delete → riga rimossa; deleteWhere → rimosse tutte le righe del medico;
  - sequenza mista → l'ordine della coda è rispettato;
  - mutazione su riga assente dall'istantanea → non eccezione (creata altrove).
- `test/data/sqlite_store_test.dart` (con `sqflite_common_ffi` in memoria)
  - snapshot put/get, scadenza, payload corrotto scartato, `row_count` incoerente scartato;
  - coda: `enqueue` preserva l'ordine `seq`; `markFailed` non la rimuove; `requeueFailed` la rimette in
    coda; `removeMutation` la elimina.
- `test/data/mutation_sync_test.dart` (store finto, nessuna rete)
  - 3 mutazioni, 2 riuscite e 1 rifiutata → le 2 rimosse, la 1 marcata `failed`, ciclo completato;
  - errore di rete alla prima → coda intatta, `offline = true`;
  - errore 5xx → coda intatta, retry pianificato;
  - **due `flush()` concorrenti → un solo ciclo**, nessuna mutazione inviata due volte;
  - **`write()` con rete assente → restituisce `synced: false`** e la mutazione è su disco;
  - **`write()` con server che risponde 400 → solleva `RejectedWriteException`** e la mutazione resta
    come `failed` (non sparisce);
  - **`write()` con rete presente → `synced: true`** e coda vuota.

### 14.2 Checklist manuale (rete attiva)

- Login anonimo → `HomeScreen`; logout → `LoginScreen`; riavvio con sessione attiva.
- Caricamento ASL, distretti, zone, aree, specializzazioni, medici, fasce.
- Filtri zona/distretto/area e mappe `zonaPerMedico`/`distrettoPerMedico` (`nr = 0`).
- CRUD medico + fasce multiple (soft-delete, `deleteByMedicoId`).
- Generazione calendario dallo scheduler.
- Conferma/concordato/spostamento, `updateStato`, `calendarioAppuntamentoId`.
- Export Excel.
- Conteggi: ogni `getAll()` restituisce il numero atteso (log di debug del §10.6).
- **Realtime**: aprire l'app su due istanze (o un client SQL sulla dashboard), modificare un medico dalla
  seconda → la prima si aggiorna entro ~1 s senza ricaricare a mano.

### 14.3 Checklist offline (mobile/desktop)

Con rete, aprire dashboard, calendario e la lista medici (riempie la cache). Poi:

1. Disattivare la rete e riavviare l'app → dati presenti, banner "Offline".
2. Modificare un medico offline → snackbar "Salvato. In attesa di connessione", banner "1 operazione in
   attesa", **il medico modificato appare già aggiornato** nella lista (coda applicata sopra la cache).
3. Modificare lo stato di un appuntamento offline → stessa cosa, visibile nel calendario.
4. Chiudere e riaprire l'app **ancora offline** → le modifiche sono ancora lì (la coda è su disco) e il
   calendario è coerente con la coda, non solo con la cache.
5. Riattivare la rete → entro pochi secondi il banner passa a "0 in attesa", i dati si riallineano con
   il server e il medico compare aggiornato anche sull'altro dispositivo.
6. Caso di rifiuto: disattivare la rete, creare un medico con un `specializzazioneId` inesistente,
   riattivare → nella schermata operazioni pendenti compare la fallita con il messaggio del server,
   "Riprova" disponibile.
7. Forzare un errore server (es. revocare un permesso) con cache presente → l'errore **non** deve essere
   coperto dalla cache.
8. Web senza rete → errore esplicito su letture e scritture, come oggi.

### 14.4 Checklist di coerenza (il test più importante)

"Non funziona" quasi sempre significa "funziona su dati vecchi". Questi controlli vanno eseguiti a ogni
modifica del sync:

- dopo un flush riuscito, il dato locale coincide con il server (confronto con una `select` diretta);
- con la coda non vuota, la vista locale è **diversa** dalla cache (prova che `applyMutations` è in
  azione);
- con la coda vuota, la vista locale è **identica** alla cache;
- dopo un `delete` offline il medico non compare più, e ricompare se la mutazione viene marcata failed e
  scartata.

---

## 15. Rischi

| Rischio | Mitigazione |
|---|---|
| Troncamento silenzioso a 1000 righe | Conteggio esatto + paginazione + `PartialDataException` (§5) |
| Pagine incoerenti per `OFFSET` senza ordine | `.order(pk)` obbligatorio + controllo PK duplicate |
| Cache che maschera errori reali | Fallback solo su `NetworkFailure`; il resto risale |
| Cache obsoleta | Scadenza 7 giorni + refetch post-flush + refetch realtime + banner |
| Coda che si blocca per una mutazione invalida | Errore definitivo → `failed` + si prosegue; riprova/scarta in UI |
| Coda corrotta o formato cambiato | Versione del database; `onUpgrade` ricrea le tabelle (coda persa: documentato) |
| Doppio invio dopo un crash | Operazioni idempotenti (`upsert`, `update`, `delete`) — condizione §1.3 |
| Conflitto su modifica concorrente | Last-write-wins, identico a oggi; §12.2 |
| Realtime non disponibile | L'app resta corretta: refetch su richiesta + coda |
| Errore di schema/RLS interpretato come offline | `NetworkFailure` solo per timeout e `http.ClientException` |
| `max-rows` diverso tra ambienti | Il ciclo usa il `count`, non la lunghezza della pagina |
| Credenziali | `anonKey` solo via `--dart-define`; mai `service_role` nell'app; `.env` e `serviceAccountKey.json` fuori da git |
| Rollback | Modelli/scheduler/usecase intatti; progetto Firebase mantenuto fino alla validazione |

---

## 16. Cosa non cambia

- `lib/core/models/*` — invariati, **tranne** i due `catch` di `fascia_oraria.dart` (§10.3).
- `lib/domain/scheduler/calendar_scheduler.dart` — invariato **tranne** `_fasciaVuota` (§10.4).
- `lib/presentation/screens/*` — invariati, tranne `login_screen.dart` (eccezione Auth), il banner di
  stato in `home_screen.dart`, la nuova schermata operazioni pendenti e i `try/catch` sui salvataggi.
- Nomi e API pubbliche dei provider Riverpod usati dalle schermate.
- Formato dati: identico campo per campo, id compresi.
- Flusso `proposto → confermato → concordato → fatto/annullato`, soft-delete, `refreshTriggerProvider`.
- **Comportamento offline**: letture dalla cache, scritture accodate e inviate al ritorno della rete,
  come con Firestore.



