# Migrazione Firebase → Supabase (script Python)

Questa cartella contiene i due script per:

1. **creare/inizializzare le tabelle** su Supabase/Postgres;
2. **copiare tutti i dati** da Firebase Firestore alle nuove tabelle.

> Questa fase **non modifica l'app Flutter**. Gli script sono autonomi e usano
> `psycopg` + `firebase-admin`.

## Contenuto

| File | Scopo |
|---|---|
| `create_tables.py` | Crea tabelle, indici, RLS e grants. Idempotente. |
| `migrate_data.py` | Svuota le tabelle e reinserisce tutti i dati da Firestore. |
| `config.py` | Lettura `.env` e connessione condivisa. |
| `.env.example` | Modello dei parametri di connessione. |
| `.gitignore` | Esclude `.env`, venv e cache. |
| `requirements.txt` | Dipendenze Python. |
| `add_medici_disattivato.sql` | Aggiunge `medici.disattivato` a un database esistente (SQL Editor). |
| `add_medico_email.sql` | Aggiunge `medici.email` a un database esistente (scheda medico + dialogo email Prodotti). |
| `add_annotazioni.sql` | Aggiunge `calendario_appuntamenti.annotazioni` a un database esistente. |
| `add_periodi_non_lavorativi.sql` | Aggiunge la tabella `periodi_non_lavorativi` a un database esistente. |
| `add_catalogo_prodotti.sql` | Aggiunge il catalogo (`categorie`, `prodotti`, `attributi`, `varianti`) a un database esistente. |
| `export_medici_fasce.py` | Esporta medici e fasce in Excel (una riga per fascia, ID in fondo). |
| `import_catalogo.py` | Importa il catalogo Aquavis (`catalogo.json`) in `categorie`, `prodotti`, `attributi`, `varianti`. |
| `backup_db.py` | Backup logico di schema e dati (JSON + SQL), senza `pg_dump`. |
| `backup_pg_dump.ps1` | Backup con `pg_dump` (client da pgAdmin 4 o binari portatili), file `.dump` con timestamp. |
| `restore_db.py` | Ripristina un backup fatto da `backup_db.py`. |

## 1. Preparazione

```powershell
cd scripts/supabase

python -m venv .venv
.\.venv\Scripts\Activate.ps1

pip install -r requirements.txt

copy .env.example .env
```

Poi apri `scripts/supabase/.env` e compila:

```ini
SUPABASE_DB_URL=postgresql://postgres.<project-ref>:<password>@aws-0-<region>.pooler.supabase.com:5432/postgres
FIREBASE_CREDENTIAL_PATH=../serviceAccountKey.json
FIREBASE_PROJECT_ID=informatorems-784a1
```

La connection string si trova in **Supabase Dashboard → Connect → Session pooler
(porta 5432)**. Se la password contiene `@`, `#`, `:`, `/` o `?`, va codificata
come URL (es. `p@ss` → `p%40ss`).

Il service account Firebase è già presente in `scripts/serviceAccountKey.json`
(è ignorato da git). Non committare né il file né `.env`.

## 2. Creazione tabelle

```powershell
python create_tables.py
```

Crea (o aggiorna) queste tabelle:

`asl`, `distretti`, `zone`, `specializzazioni`, `aree`, `medici`,
`fasceOrarie`, `calendario_appuntamenti`, `periodi_non_lavorativi`,
`configurazioni`, `categorie`, `prodotti`, `attributi`, `varianti`.

Le tabelle dismesse `appuntamenti` e `storico_appuntamenti` (usate solo dal dead
code rimosso dall'app) vengono eliminate con un `drop table if exists`, così
spariscono anche da un database già migrato.

Le colonne mantengono **gli stessi nomi dei campi Firestore** (camelCase,
compreso `"Area"`), così l'app Flutter potrà usare i model esistenti senza
modifiche. Le date sono `text` in formato ISO-8601.

Viene abilitata la RLS con una policy `authenticated_all` per il ruolo
`authenticated` (l'utente anonimo Supabase dopo `signInAnonymously()` ha quel
ruolo). È lo stesso livello di apertura che aveva Firebase.

## 3. Verifica senza scrivere (consigliata)

```powershell
python migrate_data.py --dry-run
```

Legge Firestore, normalizza i documenti e stampa il numero di righe per
collection, senza toccare Supabase.

## 4. Migrazione dati

```powershell
python migrate_data.py
```

Comportamento:

- legge tutte le collection da Firestore;
- normalizza i campi legacy (`idDistretto`, `zonaIdEsteso`, `strutturaEstesa`,
  `indirizzoEsteso`, `specializzazione` per nome, date/datetime, booleani);
- **svuota tutte le tabelle** (`truncate ... cascade`) e reinserisce;
- usa una **singola transazione**: in caso di errore o conteggi non coerenti
  esegue il rollback e non lascia dati a metà;
- al termine confronta, per ogni tabella, righe attese e righe presenti,
  fallendo se non coincidono.

Ordine di importazione (FK-safe):

```
asl → distretti → zone → specializzazioni → aree → medici → fasceOrarie
→ calendario_appuntamenti
```

## Esportazione medici e fasce in Excel

```powershell
python export_medici_fasce.py
python export_medici_fasce.py --output mio_file.xlsx
```

Genera un foglio `Medici` con **una riga per fascia** (un medico con più fasce
compare più volte, anagrafica ripetuta) e un medico senza fasce ha comunque una
riga. L'ultima riga chiude con **ID Medico** e **ID Fascia**, le chiavi per un
UPDATE del database dal foglio.

Colonne: `Medico | Nr. Distretto | Distretto | Zona | Area | Struttura |
Indirizzo | Medico disattivato | Fascia nr | Fascia inizio | Fascia fine |
Giorni | Fascia disattivata | Periodicità | Annotazioni medico | Telefono |
Prodotti | Durata visita | ID Medico | ID Fascia`. La **specializzazione non è
esportata**.

Per **Distretto** e **Area** il foglio riporta il **nome** (il nome breve
mostrato in liste e filtri), non la descrizione estesa: sono due colonne
distinte in tabella (`distretti.nome`/`descrizione`, `aree."Nome"/"Area"`).
Se il nome è vuoto si usa la descrizione come riserva, come fa l'app
(`Distretto.etichetta`, `Area.etichetta`). I ritorni a capo nei nomi
(`"CASERTA\nCAIAZZO"`) diventano spazi singoli. **Nr. Distretto** è il numero
del distretto (`distretti.nrDistretto`) e precede il nome, così si leggono
insieme (`41 | FRATTA`).

Formattazione: intestazione in grassetto su sfondo, **prima riga bloccata**,
**bande alternate al cambio di medico**, larghezze di colonna ragionate.
Le fasce soft-deleted (`deleted = true`) sono escluse, come nell'app.

## Import del catalogo prodotti

```powershell
cd scripts/supabase
python import_catalogo.py --dry-run     # analizza il JSON, non scrive
python import_catalogo.py               # importa su Supabase (da .env)
python import_catalogo.py --file "C:\percorso\catalogo.json"
```

Richiede che il catalogo sia già stato creato con `add_catalogo_prodotti.sql`.
Mappa `categorie_menu` -> `categorie`; ogni prodotto -> una riga di `prodotti`
(`prezzo_listino` -> `listini`, `in_offerta` -> `offerta`, prima immagine ->
`urlfoto`/`pathFoto`); `attributi` del prodotto -> `attributi` + una riga di
`varianti` per ogni valore. Idempotente: prodotti in upsert per id, varianti
del prodotto cancellate e reinserite. Gli SKU che contengono "natale" (anche
minuscolo) sono saltati. I prodotti senza una categoria corrispondente
finiscono nella categoria **"senza categoria"**, creata dallo script se non
esiste. Lo script adegua da solo le larghezze delle colonne
che il catalogo reale supera (`prodotti.nome` -> text, `attributi.nome`/
`varianti.attrib` -> varchar(20), `varianti.valore` -> varchar(100)).

## Backup e ripristino del database

Navicat Lite non include il backup e il piano Supabase gratuito non ha backup
automatici: finché resta il piano gratuito i backup vanno fatti da qui.

### Backup con gli script (nessun programma da installare)

```powershell
cd scripts/supabase
.\.venv\Scripts\Activate.ps1

python backup_db.py                          # backup completo, poi zip
python backup_db.py --output D:\backup\aquavis
python backup_db.py --format json            # solo JSON (per restore_db.py)
python backup_db.py --format sql             # solo SQL (per Navicat/SQL Editor)
python backup_db.py --no-zip                 # lascia la cartella senza zip
```

Crea `backups/backup_<anno><mese><giorno>_<ora><minuti><secondi>/` (e lo `.zip`
accanto) con:

| File | Contenuto |
|---|---|
| `schema.sql` | DDL completo: tabelle, colonne, indici, foreign key, trigger `updatedAt`, RLS, grant, publication realtime. Ricavato da `create_tables.py`. |
| `dati.sql` | `insert` di tutte le righe, in ordine padre → figlio, più `setval` delle sequenze identity. Si esegue da Navicat Lite o dallo SQL Editor di Supabase. |
| `json/<tabella>.json` | Una tabella per file (`colonne` + `righe`), letto da `restore_db.py`. |
| `manifest.json` | Data, database di provenienza, righe per tabella. |

Lo script elenca **tutte** le tabelle dello schema `public`, comprese quelle
che non conosce (avvisa se ne trova). Il backup contiene dati personali: la
cartella `backups/` è in `.gitignore`, non caricarla su servizi pubblici.

### Ripristino

```powershell
# su un database già inizializzato (schema presente)
python restore_db.py --input backups\backup_20261211_102234.zip

# anche lo schema, se il database è nuovo o vuoto
python restore_db.py --input backups\backup_20261211_102234.zip --schema
```

Il ripristino **svuota e riscrive** le tabelle presenti nel backup, in una sola
transazione: se qualcosa fallisce fa rollback e il database resta com'era.
Chiede conferma (scrivi `SI`); `--yes` la salta. Le tabelle assenti dal
database ma vuote nel backup (le vecchie `appuntamenti`/`storico_appuntamenti`)
vengono saltate con un avviso; se una tabella assente **contiene righe** lo
script si ferma.

In alternativa `dati.sql` è un file SQL normale: si apre in Navicat Lite e si
esegue sullo schema ricreato con `create_tables.py` (o con `schema.sql`).

### Backup con `pg_dump` (consigliato)

`pg_dump` è lo strumento "ufficiale" e cattura anche cose fuori da
`create_tables.py` (funzioni, estensioni, grant particolari).

Su Windows **pgAdmin 4 include già i binari client** (`pg_dump` 18.x): non serve
installare il server né altro PostgreSQL. Lo script li trova da solo:

```powershell
# default: scripts/supabase/backups/backup_<timestamp>.dump (ignorato da git)
.\backup_pg_dump.ps1

# percorso esplicito
.\backup_pg_dump.ps1 -Output D:\backup\aquavis.dump

# client in un percorso non standard
.\backup_pg_dump.ps1 -PgDump C:\tools\pgsql\bin\pg_dump.exe
```

Lo script legge `SUPABASE_DB_URL` da `.env` (oppure dall'ambiente o da
`-DatabaseUrl`), cerca `pg_dump` in pgAdmin 4, `C:\tools\pgsql\bin`,
`%ProgramFiles%\PostgreSQL` e nel `PATH`, e **non sovrascrive mai** un file
esistente. La password non viene stampata.

Equivale a:

```powershell
# la connection string sta in .env (Session pooler, porta 5432)
$env:SUPABASE_DB_URL = (Get-Content .env | Select-String '^SUPABASE_DB_URL=').ToString().Split('=',2)[1]

& 'C:\Program Files\pgAdmin 4\runtime\pg_dump.exe' $env:SUPABASE_DB_URL `
  --schema=public --no-owner --no-privileges `
  -Fc -f "backup_$(Get-Date -Format yyyyMMdd_HHmmss).dump"
```

Ripristino (lo script stampa il comando già con il percorso giusto):

```powershell
& 'C:\Program Files\pgAdmin 4\runtime\pg_restore.exe' --clean --if-exists `
  --no-owner --no-privileges -d $env:SUPABASE_DB_URL backup_....dump
```

Se preferisci non usare pgAdmin, gli stessi eseguibili arrivano con l'archivio
portatile «PostgreSQL Binaries» (zip, nessuna installazione): punta `-PgDump`
alla sua cartella `bin`, oppure mettila nel `PATH`.

Usa la porta **5432** (Session pooler): il transaction pooler (6543) non
supporta `pg_dump`. Il file `.dump` è binario ma va trattato come i JSON: dati
personali, non committarlo (`.gitignore` lo esclude già).

## Note e limiti

- **Doppia esecuzione**: `migrate_data.py` è distruttivo per scelta (wipe +
  reinserimento). Rieseguirlo riporta Supabase all'istantanea attuale di
  Firebase, cancellando modifiche fatte nel frattempo su Supabase.
- **Backup**: esegui un export Firestore prima della prima migrazione e non
  spegnere il progetto Firebase finché l'app non è stata validata su Supabase.
- **Foreign key**: `create_tables.py` crea vincoli `ON DELETE RESTRICT` per
  `distretti.codiceAsl`, `medici.specializzazioneId`,
  `fasceOrarie.distrettoId/zonaId/idArea`,
  `calendario_appuntamenti.medicoId/fasciaOrariaId`, più gli indici sulle
  colonne referenzianti. Impediscono di cancellare un padre che ha figli.
  `medici.calendarioAppuntamentoId` resta **senza** vincolo: creerebbe un
  ciclo con `calendario_appuntamenti.medicoId`. Prima di aggiungerle i dati
  devono essere privi di orfani e di stringhe vuote: verificato con
  `integration_test/fk_diagnostica_test.dart` (0 violazioni).
- **Id**: i document id Firestore sono conservati come PK `text`; i nuovi
  record creati dall'app useranno UUID v4.
- **RLS**: le policy sono volutamente permissive (equivalenti allo stato
  attuale). Se servirà isolamento per utente, andrà aggiunta una colonna
  `user_id` e policy dedicate.
- **Chiavi**: la `SUPABASE_DB_URL` include la password del database. Va tenuta
  solo in `.env` locale o in variabili d'ambiente, mai nel repository.
