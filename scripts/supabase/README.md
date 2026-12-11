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
