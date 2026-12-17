"""Backup logico del database Supabase (schema + dati).

Perché esiste: Navicat Lite non ha il backup, e questo progetto usa il piano
Supabase gratuito (nessun backup automatico). Lo script produce una cartella
(poi zippata) con:

  schema.sql   -> DDL completo, ricavato da create_tables.py (fonte dello schema)
  dati.sql     -> INSERT di tutte le righe, per ripristinare da SQL Editor
  json/*.json  -> una tabella per file (colonne + righe), per restore_db.py
  manifest.json-> data, righe per tabella, database di provenienza

Non usa `pg_dump`: funziona con il solo venv della cartella. Se hai installato
i binari di PostgreSQL, `pg_dump` resta la scelta migliore (vedi README.md).

Uso (da scripts/supabase, con il venv attivo):
    python backup_db.py
    python backup_db.py --output D:\\backup\\aquavis
    python backup_db.py --format json      # solo JSON (restore via Python)
    python backup_db.py --format sql       # solo SQL (restore via Navicat/Editor)
    python backup_db.py --no-zip           # lascia la cartella, non lo zip
"""

from __future__ import annotations

import argparse
import base64
import json
import sys
import zipfile
from datetime import date, datetime, time, timezone
from decimal import Decimal
from pathlib import Path
from typing import Any

from psycopg import sql

import create_tables as ct
from config import SUPABASE_DB_URL, describe_db_url, get_connection

BASE_DIR = Path(__file__).resolve().parent
TABLE_NAMES = list(ct.TABLE_NAMES)


def to_jsonable(value: Any) -> Any:
    """Converte i tipi psycopg in qualcosa che json.dump sappia scrivere."""
    if value is None or isinstance(value, (bool, int, float, str)):
        return value
    if isinstance(value, Decimal):
        # I soldi (numeric) diventano stringa: float perderebbe i centesimi.
        return str(value)
    if isinstance(value, (datetime, date, time)):
        return value.isoformat()
    if isinstance(value, (bytes, bytearray, memoryview)):
        return {"__base64__": base64.b64encode(bytes(value)).decode("ascii")}
    if isinstance(value, (list, tuple)):
        return [to_jsonable(v) for v in value]
    if isinstance(value, dict):
        return {str(k): to_jsonable(v) for k, v in value.items()}
    return str(value)


def from_jsonable(value: Any) -> Any:
    """Inverso di to_jsonable, per restore_db.py."""
    if isinstance(value, dict) and set(value) == {"__base64__"}:
        return base64.b64decode(value["__base64__"])
    if isinstance(value, list):
        return [from_jsonable(v) for v in value]
    if isinstance(value, dict):
        return {k: from_jsonable(v) for k, v in value.items()}
    return value


def tabelle_presenti(conn) -> list[str]:
    """Tutte le tabelle base dello schema public, in ordine alfabetico.

    Se compare una tabella non elencata in create_tables.py la includiamo
    comunque: un backup non deve perdere dati solo perché lo script dello
    schema non conosce una tabella nuova.
    """
    with conn.cursor() as cur:
        cur.execute(
            "select tablename from pg_tables "
            "where schemaname = 'public' order by tablename"
        )
        return [row[0] for row in cur.fetchall()]


def ordine_inserimento(tabelle: list[str]) -> list[str]:
    """Padri prima dei figli, ricavando le dipendenze da FOREIGN_KEYS.

    Serve al restore: le FK sono ON DELETE RESTRICT e non deferibili, quindi
    un figlio inserito prima del padre verrebbe rifiutato.
    """
    presenti = set(tabelle)
    padri: dict[str, set[str]] = {t: set() for t in tabelle}
    for figlia, _col, padre, _pcol, _on_delete in ct.FOREIGN_KEYS:
        if figlia in presenti and padre in presenti and figlia != padre:
            padri[figlia].add(padre)

    ordinate: list[str] = []
    stato: dict[str, str] = {}

    def visita(tabella: str) -> None:
        stato_tabella = stato.get(tabella)
        if stato_tabella == "fatto" or stato_tabella == "in corso":
            return
        stato[tabella] = "in corso"
        for p in sorted(padri[tabella]):
            visita(p)
        stato[tabella] = "fatto"
        ordinate.append(tabella)

    for t in tabelle:
        visita(t)
    return ordinate


def leggi_tabella(conn, tabella: str) -> tuple[list[str], list[list[Any]]]:
    with conn.cursor() as cur:
        cur.execute(
            sql.SQL("select * from public.{}").format(sql.Identifier(tabella))
        )
        colonne = [d.name for d in cur.description]
        righe = [list(r) for r in cur.fetchall()]
    return colonne, righe


def colonne_identity(conn) -> list[tuple[str, str]]:
    with conn.cursor() as cur:
        cur.execute(
            "select table_name, column_name from information_schema.columns "
            "where table_schema = 'public' and is_identity = 'YES' "
            "order by table_name, ordinal_position"
        )
        return [(r[0], r[1]) for r in cur.fetchall()]


def scrivi_inserts(conn, fh, tabella: str, colonne: list[str],
                   righe: list[list[Any]], batch: int = 200) -> None:
    """Scrive INSERT multi-riga con i valori già quotati da psycopg."""
    if not righe:
        return
    intestazione = sql.SQL("insert into public.{} ({}) values ").format(
        sql.Identifier(tabella),
        sql.SQL(", ").join(sql.Identifier(c) for c in colonne),
    )

    def gruppo(riga: list[Any]) -> sql.Composable:
        return (
            sql.SQL("(")
            + sql.SQL(", ").join(sql.Literal(v) for v in riga)
            + sql.SQL(")")
        )

    for inizio in range(0, len(righe), batch):
        blocco = righe[inizio:inizio + batch]
        statement = (
            intestazione
            + sql.SQL(", ").join(gruppo(riga) for riga in blocco)
            + sql.SQL(";\n")
        )
        fh.write(statement.as_string(conn))


def scrivi_setval(conn, fh, tabella: str, colonna: str) -> None:
    """Riallinea la sequenza di una colonna identity dopo INSERT espliciti."""
    statement = sql.SQL(
        "select setval(pg_get_serial_sequence({tabella}, {colonna}), "
        "coalesce(max({colonna_q}), 0) + 1, false) from public.{tabella_q};\n"
    ).format(
        tabella=sql.Literal(f'public."{tabella}"'),
        colonna=sql.Literal(colonna),
        colonna_q=sql.Identifier(colonna),
        tabella_q=sql.Identifier(tabella),
    )
    fh.write(statement.as_string(conn))


def schema_sql() -> str:
    """DDL ricavato da create_tables.py, la fonte dello schema del progetto."""
    # Niente DROP_STATEMENTS: create_tables.py elimina le tabelle legacy
    # `appuntamenti`/`storico_appuntamenti` come passo di migrazione, ma un
    # file di backup non deve cancellare nulla da un database che lo applica.
    statements = (
        ct.CREATE_STATEMENTS
        + ct.add_column_statements()
        + ct.updated_at_statements()
        + ct.fk_index_statements()
        + ct.foreign_key_statements()
        + ct.rls_statements()
        + ct.GRANT_STATEMENTS
    )
    parti = [
        "-- Schema Aquavis generato da create_tables.py\n"
        "-- Include tabelle, indici, foreign key, trigger updatedAt, RLS e grant.\n\n"
    ]
    for statement in statements:
        parti.append(statement.strip().rstrip(";") + ";\n\n")

    # Publication realtime: su un database nuovo può non esistere ancora.
    # I nomi sono costanti di create_tables.py, quindi basta quotarli a mano.
    tabelle = ", ".join("'" + t.replace("'", "''") + "'" for t in ct.REALTIME_TABLES)
    parti.append(
        "do $$\n"
        "declare t text;\n"
        "begin\n"
        "  if exists (select 1 from pg_publication "
        "where pubname = 'supabase_realtime') then\n"
        f"    foreach t in array array[{tabelle}]\n"
        "    loop\n"
        "      begin\n"
        "        execute format('alter publication supabase_realtime "
        "add table public.%I', t);\n"
        "      exception when duplicate_object then null;\n"
        "      end;\n"
        "    end loop;\n"
        "  end if;\n"
        "end $$;\n\n"
        "notify pgrst, 'reload schema';\n"
    )
    return "".join(parti)


def crea_zip(cartella: Path) -> Path:
    archivio = cartella.with_suffix(".zip")
    with zipfile.ZipFile(archivio, "w", zipfile.ZIP_DEFLATED) as z:
        for file in sorted(cartella.rglob("*")):
            if file.is_file():
                z.write(file, file.relative_to(cartella.parent))
    return archivio


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")

    parser = argparse.ArgumentParser(description="Backup logico del database Supabase.")
    parser.add_argument(
        "--output", default=str(BASE_DIR / "backups"),
        help="Cartella dove creare il backup (default: scripts/supabase/backups).",
    )
    parser.add_argument(
        "--format", choices=("json", "sql", "both"), default="both",
        help="Formato dei dati (default: entrambi).",
    )
    parser.add_argument(
        "--no-zip", action="store_true",
        help="Lascia la cartella del backup senza creare lo .zip.",
    )
    args = parser.parse_args()

    adesso = datetime.now(timezone.utc)
    timestamp = adesso.astimezone().strftime("%Y%m%d_%H%M%S")
    destinazione = Path(args.output).expanduser().resolve()
    cartella = destinazione / f"backup_{timestamp}"
    cartella.mkdir(parents=True, exist_ok=False)

    print("=" * 70)
    print("BACKUP DATABASE SUPABASE")
    print("=" * 70)

    conn = get_connection()
    try:
        print(f"Connesso a {describe_db_url(SUPABASE_DB_URL)}")
        presenti = tabelle_presenti(conn)
        tabelle = ordine_inserimento(presenti)
        ignote = [t for t in presenti if t not in TABLE_NAMES]
        if ignote:
            print(f"Attenzione: tabelle non in create_tables.py: {', '.join(ignote)}")

        # schema.sql
        (cartella / "schema.sql").write_text(schema_sql(), encoding="utf-8")
        print("schema.sql: scritto")

        sql_fh = None
        if args.format in ("sql", "both"):
            sql_fh = open(cartella / "dati.sql", "w", encoding="utf-8", newline="\n")
            sql_fh.write("-- Dati del backup, in ordine padre -> figlio.\n")
            sql_fh.write("-- Ripristinabile da Navicat Lite o Supabase SQL Editor.\n")
            sql_fh.write("begin;\n")

        json_dir = None
        if args.format in ("json", "both"):
            json_dir = cartella / "json"
            json_dir.mkdir()

        conteggi: dict[str, int] = {}
        for tabella in tabelle:
            colonne, righe = leggi_tabella(conn, tabella)
            conteggi[tabella] = len(righe)
            print(f"  {tabella}: {len(righe)} righe")

            if json_dir is not None:
                contenuto = {
                    "tabella": tabella,
                    "colonne": colonne,
                    "righe": [[to_jsonable(v) for v in riga] for riga in righe],
                }
                (json_dir / f"{tabella}.json").write_text(
                    json.dumps(contenuto, ensure_ascii=False, indent=2),
                    encoding="utf-8",
                )

            if sql_fh is not None:
                scrivi_inserts(conn, sql_fh, tabella, colonne, righe)

        if sql_fh is not None:
            for tabella, colonna in colonne_identity(conn):
                if tabella in conteggi:
                    scrivi_setval(conn, sql_fh, tabella, colonna)
            sql_fh.write("commit;\n")
            sql_fh.close()

        manifest = {
            "creato_utc": adesso.isoformat(),
            "database": describe_db_url(SUPABASE_DB_URL),
            "formato": args.format,
            "righe_per_tabella": conteggi,
            "totale_righe": sum(conteggi.values()),
        }
        (cartella / "manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8"
        )
    finally:
        conn.close()

    totale = sum(conteggi.values())
    print("-" * 70)
    print(f"Tabelle: {len(conteggi)}   Righe totali: {totale}")
    print(f"Cartella: {cartella}")
    if not args.no_zip:
        archivio = crea_zip(cartella)
        print(f"Archivio: {archivio}")
    print("Backup completato.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
