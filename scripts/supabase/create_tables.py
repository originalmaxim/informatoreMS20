"""Crea/aggiorna lo schema Supabase (Postgres) per informatoreMS.

Uso:
    cd scripts/supabase
    python create_tables.py

Legge la connection string da scripts/supabase/.env (SUPABASE_DB_URL).
Lo script è idempotente: usa `create table if not exists`, `create index
if not exists`, ricrea le policy RLS e completa la publication
`supabase_realtime` saltando le tabelle già presenti. Elimina anche le
tabelle dismesse `appuntamenti` e `storico_appuntamenti`.

Aggiunge anche la colonna di audit `updatedAt` (con il trigger che la
mantiene) a tutte le tabelle: per un database già esistente l'equivalente
da incollare nel SQL Editor è `add_updated_at.sql`.

Nota: i nomi delle colonne sono identici ai campi Firestore (camelCase,
incluso "Area" maiuscolo), quindi vanno sempre quotati tra doppi apici.
"""
from __future__ import annotations

from config import SUPABASE_DB_URL, describe_db_url, get_connection

# ---------------------------------------------------------------------------
# DDL
# ---------------------------------------------------------------------------

# Colonna di audit gestita dal server.
#
# PostgreSQL non ha l'equivalente di `ON UPDATE CURRENT_TIMESTAMP` di MySQL:
# `DEFAULT` si valuta solo sull'INSERT, quindi su UPDATE il valore lo deve
# mettere un trigger (vedi `updated_at_statements()`).
#
# È un metadato: l'app non la scrive (`toJson` non la include) ma la legge,
# perché `CalendarioAppuntamento` la espone come `ultimaScrittura` e lo
# Storico la usa per l'ordinamento "Data inserimento".
UPDATED_AT_COLUMN = "updatedAt"

# Definizione della colonna. La usano sia le CREATE TABLE qui sotto sia
# l'ALTER per i database già esistenti: il nome sta in un posto solo.
UPDATED_AT_DDL = f'"{UPDATED_AT_COLUMN}" timestamptz not null default now()'

CREATE_STATEMENTS = [
    # ---------------- Anagrafica ----------------
    f"""
    create table if not exists public.asl (
      "codice"      integer primary key,
      "descrizione" text not null,
      {UPDATED_AT_DDL}
    )
    """,
    f"""
    create table if not exists public.distretti (
      "codice"      integer primary key,
      "nrDistretto" integer not null,
      "nome"        text not null default '',
      "descrizione" text not null,
      "codiceAsl"   integer not null,
      {UPDATED_AT_DDL}
    )
    """,
    f"""
    create table if not exists public.zone (
      "id"        text primary key,
      "nome"      text not null,
      "coloreHex" text not null default '#4ECDC4',
      {UPDATED_AT_DDL}
    )
    """,
    f"""
    create table if not exists public.specializzazioni (
      "id"        text primary key,
      "nome"      text not null,
      "icona"     text,
      {UPDATED_AT_DDL}
    )
    """,
    f"""
    create table if not exists public.aree (
      "id"        text primary key,
      "Nome"      text not null default '',
      "Area"      text not null,
      {UPDATED_AT_DDL}
    )
    """,
    f"""
    create table if not exists public.medici (
      "id"                        text primary key,
      "nome"                      text not null,
      "specializzazioneId"        text,
      "periodicitaGiorni"         integer not null default 30,
      "calendarioAppuntamentoId"  text,
      "annotazioni"               text,
      "telefono"                  text,
      "email"                     text,
      "prodotti"                  text,
      "disattivato"               boolean not null default false,
      {UPDATED_AT_DDL}
    )
    """,
    # ---------------- Fasce orarie ----------------
    f"""
    create table if not exists public."fasceOrarie" (
      "id"                text primary key,
      "idMedico"          text not null,
      "nr"                integer not null default 0,
      "minutiInizio"      integer not null default 0,
      "minutiFine"        integer not null default 0,
      "slotDisponibili"   integer not null default 1,
      "giorniSettimana"   text[],
      "distrettoId"       integer,
      "zonaId"            text,
      "struttura"         text,
      "indirizzo"         text,
      "tempoVisitaMinuti" integer,
      "deleted"           boolean not null default false,
      "isFittizia"        boolean not null default false,
      "idArea"            text,
      {UPDATED_AT_DDL}
    )
    """,
    """
    create index if not exists idx_fasce_deleted
      on public."fasceOrarie" ("deleted")
    """,
    # ---------------- Appuntamenti ----------------
    f"""
    create table if not exists public.calendario_appuntamenti (
      "id"              text primary key,
      "medicoId"        text,
      "data"            text not null,
      "note"            text,
      "stato"           text not null default 'proposto',
      "dataCreazione"   text,
      "fasciaNumero"    integer,
      "fasciaOrariaId"  text,
      "annotazioni"     text,
      {UPDATED_AT_DDL}
    )
    """,
    # ---------------- Periodi non lavorativi ----------------
    # Intervalli in cui non si lavora per NESSUNO (ferie, festivi, chiusure).
    # Lo scheduler li salta. Le date sono giorni interi ('YYYY-MM-DD'), così
    # il confronto non dipende dall'ora; la fine è inclusa.
    f"""
    create table if not exists public.periodi_non_lavorativi (
      "id"          text primary key,
      "dataInizio"  text not null,
      "dataFine"    text not null,
      "descrizione" text,
      {UPDATED_AT_DDL}
    )
    """,
    # ---------------- Configurazioni / preferenze ----------------
    # Chiave composta (utente, chiave): ogni utente ha le proprie
    # preferenze, condivisibili tra dispositivi. L'app oggi usa
    # `SharedPreferences`; questa tabella è pronta per quando servirà
    # sincronizzarle.
    f"""
    create table if not exists public.configurazioni (
      "utente" text not null,
      "chiave" text not null,
      "valore" text not null,
      {UPDATED_AT_DDL},
      primary key ("utente", "chiave")
    )
    """,
    # ---------------- Catalogo prodotti ----------------
    # Modulo catalogo: `categorie` -> `prodotti` -> `varianti`, con gli
    # `attributi` (taglia, colore, ...) a cui puntano le varianti.
    #
    # Scelte:
    # - `bigint generated by default as identity` per gli id auto-incrementali:
    #   le sequenze sono interne alla colonna (niente permessi da concedere) e
    #   non si bucano come con `serial`.
    # - `numeric(8,2)` per i prezzi: `double(8,2)` è sintassi MySQL, e per i
    #   soldi il decimale esatto evita gli arrotondamenti binari.
    # - `attributi.nome` è la PK: realizza l'"idx unique" della specifica ed è
    #   il target di `varianti.attrib`.
    # - `prodotti.sku` ha un indice unico (sotto): lo richiede la FK di
    #   `varianti`, che referenzia lo SKU e non l'id.
    f"""
    create table if not exists public.categorie (
      "id"          bigint generated by default as identity primary key,
      "descrizione" varchar(50) not null default '',
      {UPDATED_AT_DDL}
    )
    """,
    f"""
    create table if not exists public.prodotti (
      "id"          bigint generated by default as identity primary key,
      "sku"         varchar(30) not null,
      "nome"        text not null default '',
      "descrizione" text,
      "idcateg"     bigint,
      "offerta"     boolean not null default false,
      "listini"     numeric(8,2),
      "prezzo"      numeric(8,2),
      "disponibile" boolean not null default false,
      "url"         varchar(250),
      "urlfoto"     varchar(250),
      "pathFoto"    varchar(250),
      {UPDATED_AT_DDL}
    )
    """,
    f"""
    create table if not exists public.attributi (
      "nome"        varchar(20) primary key,
      {UPDATED_AT_DDL}
    )
    """,
    f"""
    create table if not exists public.varianti (
      "id"          bigint generated by default as identity primary key,
      "sku"         varchar(30) not null,
      "attrib"      varchar(20) not null,
      "valore"      varchar(100),
      {UPDATED_AT_DDL}
    )
    """,
    # Target della foreign key `varianti.sku` (un FK può puntare solo a
    # colonne uniche). Dichiarato come indice unico, non come constraint:
    # `create unique index if not exists` è idempotente.
    """
    create unique index if not exists ux_prodotti_sku
      on public.prodotti ("sku")
    """,
]

# Tabelle rimosse dallo schema: l'app non le usa più (repository e use case
# eliminati in fase 9 della migrazione). Il `drop` è idempotente e serve a
# ripulire anche un database già migrato.
DROP_STATEMENTS = [
    "drop table if exists public.appuntamenti cascade",
    "drop table if exists public.storico_appuntamenti cascade",
]

TABLE_NAMES = [
    "asl",
    "distretti",
    "zone",
    "specializzazioni",
    "aree",
    "medici",
    "fasceOrarie",
    "calendario_appuntamenti",
    "periodi_non_lavorativi",
    "configurazioni",
    "categorie",
    "prodotti",
    "attributi",
    "varianti",
]

# ---------------------------------------------------------------------------
# Foreign key con ON DELETE RESTRICT
# ---------------------------------------------------------------------------
#
# Impediscono di cancellare un padre finché esistono figli: un medico con
# appuntamenti, una zona/distretto/area ancora usata da una fascia, una
# specializzazione ancora assegnata a un medico.
#
# Scelte:
# - `RESTRICT` (non `CASCADE`) perché cancellare a cascata un medico
#   portarsi dietro appuntamenti storici sarebbe distruttivo e non richiesto.
# - NON si vincola `medici.calendarioAppuntamentoId`: è il riferimento
#   "inverso" (medico -> appuntamento) e creerebbe un ciclo con
#   `calendario_appuntamenti.medicoId`. Con un ciclo, l'inserimento di un
#   medico che punta a un appuntamento non ancora inserito (o il contrario)
#   fallirebbe, e `migrate_data.py` dovrebbe inserire le righe in ordine
#   impossibile. Il campo resta un riferimento "morbido".
# - Le colonne restano nullable dove lo sono: NULL non viola il vincolo.
#
# I riferimenti testuali "vuoti" ('') NON sono NULL e violerebbero il
# vincolo: verificato sul dataset attuale, non ce ne sono.
#
# `alter table ... add constraint` non ha `if not exists`: l'idempotenza si
# ottiene con `drop constraint if exists` prima di ogni ADD.
FOREIGN_KEYS = [
    # (tabella, colonna, tabella_padre, colonna_padre, on_delete)
    ("distretti", "codiceAsl", "asl", "codice", "restrict"),
    ("medici", "specializzazioneId", "specializzazioni", "id", "restrict"),
    ("fasceOrarie", "idMedico", "medici", "id", "restrict"),
    ("fasceOrarie", "distrettoId", "distretti", "codice", "restrict"),
    ("fasceOrarie", "zonaId", "zone", "id", "restrict"),
    ("fasceOrarie", "idArea", "aree", "id", "restrict"),
    ("calendario_appuntamenti", "medicoId", "medici", "id", "restrict"),
    # `fasciaOrariaId` è opzionale (null) e la fascia si cancella solo
    # logicamente (deleted=true), quindi il vincolo non blocca l'uso normale.
    ("calendario_appuntamenti", "fasciaOrariaId", "fasceOrarie", "id",
     "restrict"),
    # Catalogo: un prodotto senza categoria esiste (idcateg null), ma una
    # categoria con prodotti dentro non si cancella. Le varianti puntano allo
    # SKU del prodotto (indice unico `ux_prodotti_sku`) e al nome
    # dell'attributo (PK di `attributi`).
    ("prodotti", "idcateg", "categorie", "id", "restrict"),
    ("varianti", "sku", "prodotti", "sku", "restrict"),
    ("varianti", "attrib", "attributi", "nome", "restrict"),
]

# Indici per le colonne referenzianti: senza, ogni DELETE sul padre esegue una
# scansione completa della tabella figlia per verificare il vincolo.
FK_INDEXES = [
    ("idx_distretti_codiceasl", "distretti", ["codiceAsl"]),
    ("idx_medici_specializzazione", "medici", ["specializzazioneId"]),
    ("idx_fasce_idmedico", "fasceOrarie", ["idMedico"]),
    ("idx_fasce_distretto", "fasceOrarie", ["distrettoId"]),
    ("idx_fasce_zona", "fasceOrarie", ["zonaId"]),
    ("idx_fasce_area", "fasceOrarie", ["idArea"]),
    ("idx_calendario_medico", "calendario_appuntamenti", ["medicoId"]),
    ("idx_calendario_fascia", "calendario_appuntamenti", ["fasciaOrariaId"]),
    ("idx_prodotti_idcateg", "prodotti", ["idcateg"]),
    ("idx_varianti_sku", "varianti", ["sku"]),
    ("idx_varianti_attrib", "varianti", ["attrib"]),
]


def foreign_key_statements() -> list[str]:
    statements: list[str] = []
    for table, col, parent, pcol, on_delete in FOREIGN_KEYS:
        name = f"fk_{table}_{col}"
        target = f"public.{quote_ident(table)}"
        statements.append(
            f"alter table {target} drop constraint if exists {quote_ident(name)}"
        )
        statements.append(
            f"alter table {target} add constraint {quote_ident(name)} "
            f"foreign key ({quote_ident(col)}) "
            f"references public.{quote_ident(parent)} ({quote_ident(pcol)}) "
            f"on delete {on_delete}"
        )
    return statements


def fk_index_statements() -> list[str]:
    return [
        f"create index if not exists {name} on public.{quote_ident(table)} "
        f"({', '.join(quote_ident(c) for c in cols)})"
        for name, table, cols in FK_INDEXES
    ]


def updated_at_statements() -> list[str]:
    """Colonna `updatedAt` + trigger `before update`, su tutte le tabelle.

    Perché un trigger: PostgreSQL non ha l'equivalente di
    `ON UPDATE CURRENT_TIMESTAMP` di MySQL — `DEFAULT` si valuta solo
    sull'INSERT. Le alternative non esistono: una colonna generata
    (`generated always as (now()) stored`) viene rifiutata perché `now()` non
    è IMMUTABLE, e `xmin` è un id di transazione, non un orario.

    Scelte:
    - `when (old is distinct from new)`: il timestamp cambia solo se la riga
      cambia davvero, come fa MySQL. Un UPDATE che riscrive gli stessi valori
      non lo tocca. Al momento della valutazione `NEW` contiene ancora il
      valore proposto dal client, quindi il confronto non si auto-invalida.
    - La funzione sovrascrive sempre il valore: il client non può imporlo.
      L'app non manda mai la colonna, quindi in pratica non cambia nulla, ma
      la colonna resta server-managed anche per gli script Python.
    - L'`alter table ... add column if not exists` serve ai database già
      esistenti: lì `create table if not exists` è un no-op e non aggiunge
      nulla.
    """
    statements = [
        f"""
        create or replace function public.set_updated_at()
        returns trigger
        language plpgsql
        as $$
        begin
          new."{UPDATED_AT_COLUMN}" := now();
          return new;
        end;
        $$;
        """
    ]
    for table in TABLE_NAMES:
        target = f"public.{quote_ident(table)}"
        trigger = quote_ident(f"trg_{table}_updated_at")
        statements.append(
            f"alter table {target} add column if not exists {UPDATED_AT_DDL}"
        )
        # `create trigger` non ha `if not exists`: idempotenza via drop prima.
        statements.append(f"drop trigger if exists {trigger} on {target}")
        statements.append(
            f"create trigger {trigger} before update on {target} "
            "for each row when (old is distinct from new) "
            "execute function public.set_updated_at()"
        )
    return statements


def quote_ident(name: str) -> str:
    """Quota un identificatore Postgres mantenendo maiuscole/minuscole."""
    return '"' + name.replace('"', '""') + '"'


def add_column_statements() -> list[str]:
    """Colonne aggiunte dopo la creazione iniziale, per i database esistenti.

    `create table if not exists` su una tabella già presente è un no-op: non
    aggiunge nulla. Senza questa lista, un database nato prima di una colonna
    nuova resterebbe senza, in silenzio, e il primo `upsert` che la contiene
    verrebbe rifiutato da PostgREST ("column ... does not exist").
    """
    return [
        # Nota libera del singolo appuntamento, distinta da `medici.annotazioni`.
        'alter table public."calendario_appuntamenti" '
        'add column if not exists "annotazioni" text',
        # Medico spento: non si propone in Pianifica e non si può selezionare
        # per un nuovo appuntamento. Distinto da `fasceOrarie.isFittizia`.
        'alter table public."medici" '
        'add column if not exists "disattivato" boolean not null default false',
        # Email del medico: facoltativa, si inserisce solo dalla scheda di
        # modifica. La propone il dialogo email della scheda Prodotti.
        'alter table public."medici" '
        'add column if not exists "email" text',
        # Nome breve, distinto dalla descrizione estesa. L'app li scrive
        # entrambi dagli editor (distretti, aree), ma la DDL iniziale non le
        # prevedeva: senza queste righe un database creato da zero nascerebbe
        # senza le colonne e il primo upsert verrebbe rifiutato da PostgREST.
        'alter table public."distretti" '
        'add column if not exists "nome" text not null default \'\'',
        'alter table public."aree" '
        'add column if not exists "Nome" text not null default \'\'',
        # Catalogo: le misure della specifica iniziale non bastano ai dati
        # veri (nome prodotto fino a 196 caratteri, attributo "Best Seller",
        # valore di variante fino a 57). Su un database creato da zero queste
        # righe sono no-op. La FK su `attributi.nome` va tolta prima del
        # cambio di tipo: `foreign_key_statements()` la rimette più avanti.
        'alter table public."varianti" '
        'drop constraint if exists "fk_varianti_attrib"',
        'alter table public."prodotti" alter column "nome" type text',
        'alter table public."attributi" alter column "nome" type varchar(20)',
        'alter table public."varianti" alter column "attrib" type varchar(20)',
        'alter table public."varianti" alter column "valore" type varchar(100)',
    ]


def rls_statements() -> list[str]:
    statements: list[str] = []
    for table in TABLE_NAMES:
        target = f"public.{quote_ident(table)}"
        statements.append(f"alter table {target} enable row level security")
        statements.append(
            f'drop policy if exists "authenticated_all" on {target}'
        )
        statements.append(
            f'create policy "authenticated_all" on {target} '
            "for all to authenticated using (true) with check (true)"
        )
    return statements


GRANT_STATEMENTS = [
    "grant usage on schema public to anon, authenticated, service_role",
    "grant all on all tables in schema public to authenticated, service_role",
    "grant all on all sequences in schema public to authenticated, service_role",
]

# PostgREST memorizza in cache lo schema: forziamo il reload dopo il DDL.
RELOAD_SCHEMA = "notify pgrst, 'reload schema'"

# ---------------------------------------------------------------------------
# Realtime
# ---------------------------------------------------------------------------

PUBLICATION = "supabase_realtime"

# Tabelle di cui l'app vuole ricevere le modifiche in tempo reale (RealtimeSync).
# Escluse di proposito `appuntamenti` e `storico_appuntamenti`: l'app non le
# legge. Aggiungerle qui sarebbe traffico inutile.
REALTIME_TABLES = [
    "asl",
    "distretti",
    "zone",
    "specializzazioni",
    "aree",
    "medici",
    "fasceOrarie",
    "calendario_appuntamenti",
    "periodi_non_lavorativi",
    "categorie",
    "prodotti",
    "attributi",
    "varianti",
]


def ensure_realtime_publication(conn) -> list[str]:
    """Aggiunge REALTIME_TABLES alla publication `supabase_realtime`.

    Restituisce l'elenco delle tabelle effettivamente aggiunte.

    Perche' serve: una tabella fuori dalla publication non emette eventi e il
    client Realtime non riceve nulla, **senza alcun errore**. Il canale si apre
    e la callback non viene mai chiamata.

    `alter publication ... add table` non ha una variante `if not exists`:
    l'idempotenza si ottiene leggendo prima lo stato da pg_publication_tables.
    """
    row = conn.execute(
        "select 1 from pg_publication where pubname = %s", (PUBLICATION,)
    ).fetchone()

    if row is None:
        # Su Supabase la publication esiste gia'; questo copre un progetto
        # ricreato da zero.
        print(f"Publication '{PUBLICATION}' assente: la creo.")
        conn.execute(f"create publication {quote_ident(PUBLICATION)}")

    presenti = {
        r[0]
        for r in conn.execute(
            "select tablename from pg_publication_tables "
            "where pubname = %s and schemaname = 'public'",
            (PUBLICATION,),
        ).fetchall()
    }

    aggiunte: list[str] = []
    for table in REALTIME_TABLES:
        if table in presenti:
            continue
        conn.execute(
            f"alter publication {quote_ident(PUBLICATION)} "
            f"add table public.{quote_ident(table)}"
        )
        aggiunte.append(table)

    return aggiunte


def main() -> None:
    # Ordine: prima le tabelle, poi la colonna di audit e i suoi trigger (le
    # tabelle devono esistere), quindi gli indici dei vincoli e le foreign key.
    # Le FK vanno dopo i dati solo quando i dati sono già presenti: qui i
    # riferimenti orfani vanno corretti prima.
    statements = (
        DROP_STATEMENTS
        + CREATE_STATEMENTS
        + add_column_statements()
        + updated_at_statements()
        + fk_index_statements()
        + foreign_key_statements()
        + rls_statements()
        + GRANT_STATEMENTS
    )

    print("Connessione a Supabase...")
    with get_connection() as conn:
        print(f"Connesso a {describe_db_url(SUPABASE_DB_URL)}")

        for statement in statements:
            conn.execute(statement)

        # La publication va completata DOPO la creazione delle tabelle.
        aggiunte = ensure_realtime_publication(conn)

        conn.execute(RELOAD_SCHEMA)

    print("Schema creato/aggiornato correttamente.")
    print("Tabelle:", ", ".join(TABLE_NAMES))
    print(f"Foreign key: {len(FOREIGN_KEYS)} vincoli (on delete restrict/set null).")
    print(f"Audit: colonna '{UPDATED_AT_COLUMN}' + trigger before update "
          f"su {len(TABLE_NAMES)} tabelle.")
    print("RLS: policy 'authenticated_all' applicata a tutte le tabelle.")
    if aggiunte:
        print(f"Realtime: aggiunte alla publication {PUBLICATION}: "
              f"{', '.join(aggiunte)}")
    else:
        print(f"Realtime: publication {PUBLICATION} gia' completa "
              f"({len(REALTIME_TABLES)} tabelle).")


if __name__ == "__main__":
    main()
