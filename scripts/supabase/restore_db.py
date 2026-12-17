"""Ripristina un backup creato da backup_db.py.

Uso (da scripts/supabase, con il venv attivo):
    python restore_db.py --input backups\\backup_20261211_103000.zip
    python restore_db.py --input backups\\backup_20261211_103000 --yes
    python restore_db.py --input ... --schema   # applica anche schema.sql

ATTENZIONE: il ripristino SVUOTA le tabelle presenti nel backup e reinserisce
le righe del file. Chiede sempre conferma, salvo `--yes`.
"""

from __future__ import annotations

import argparse
import json
import sys
import tempfile
import zipfile
from pathlib import Path
from typing import Any

from psycopg import sql

import create_tables as ct
from backup_db import from_jsonable, ordine_inserimento
from config import SUPABASE_DB_URL, describe_db_url, get_connection


def estrai_cartella(percorso: Path) -> tuple[Path, tempfile.TemporaryDirectory | None]:
    """Se l'input è uno zip lo estrae in una cartella temporanea."""
    if percorso.is_file() and zipfile.is_zipfile(percorso):
        tmp = tempfile.TemporaryDirectory(prefix="aquavis_restore_")
        with zipfile.ZipFile(percorso) as z:
            z.extractall(tmp.name)
        # Lo zip contiene la cartella del backup: scendiamo di un livello.
        voci = [p for p in Path(tmp.name).iterdir() if p.is_dir()]
        base = voci[0] if len(voci) == 1 else Path(tmp.name)
        return base, tmp
    if percorso.is_dir():
        return percorso, None
    raise SystemExit(f"Input non valido: {percorso} (serve uno .zip o una cartella)")


def leggi_manifest(cartella: Path) -> dict[str, Any]:
    file_manifest = cartella / "manifest.json"
    if not file_manifest.exists():
        raise SystemExit(f"manifest.json non trovato in {cartella}")
    return json.loads(file_manifest.read_text(encoding="utf-8"))


def leggi_tabelle(cartella: Path) -> dict[str, dict[str, Any]]:
    json_dir = cartella / "json"
    if not json_dir.is_dir():
        raise SystemExit(
            "Questo backup non contiene json/. Rieseguilo con "
            "`python backup_db.py --format json` oppure ripristina dati.sql "
            "da Navicat/SQL Editor."
        )
    backup: dict[str, dict[str, Any]] = {}
    for file in sorted(json_dir.glob("*.json")):
        contenuto = json.loads(file.read_text(encoding="utf-8"))
        backup[contenuto["tabella"]] = contenuto
    return backup


def tabelle_esistenti(conn) -> set[str]:
    with conn.cursor() as cur:
        cur.execute(
            "select tablename from pg_tables where schemaname = 'public'"
        )
        return {row[0] for row in cur.fetchall()}


def colonne_identity(conn, tabelle: list[str]) -> list[tuple[str, str]]:
    with conn.cursor() as cur:
        cur.execute(
            "select table_name, column_name from information_schema.columns "
            "where table_schema = 'public' and is_identity = 'YES' "
            "and table_name = any(%s) order by table_name, ordinal_position",
            (tabelle,),
        )
        return [(r[0], r[1]) for r in cur.fetchall()]


def ripristina(conn, backup: dict[str, dict[str, Any]]) -> None:
    tabelle = ordine_inserimento(list(backup))

    with conn.cursor() as cur:
        # Un TRUNCATE unico con CASCADE: le FK non sono deferibili e le
        # tabelle vengono svuotate tutte insieme, quindi l'ordine non conta.
        cur.execute(
            sql.SQL("truncate table {} cascade").format(
                sql.SQL(", ").join(
                    sql.SQL("public.{}").format(sql.Identifier(t))
                    for t in tabelle
                )
            )
        )

        for tabella in tabelle:
            contenuto = backup[tabella]
            colonne = contenuto["colonne"]
            righe = [
                [from_jsonable(v) for v in riga] for riga in contenuto["righe"]
            ]
            if not righe:
                continue
            statement = sql.SQL("insert into public.{} ({}) values ({})").format(
                sql.Identifier(tabella),
                sql.SQL(", ").join(sql.Identifier(c) for c in colonne),
                sql.SQL(", ").join(sql.Placeholder() for _ in colonne),
            )
            cur.executemany(statement, righe)
            print(f"  {tabella}: {len(righe)} righe")

        # Riallinea le sequenze identity dopo aver inserito id espliciti.
        for tabella, colonna in colonne_identity(conn, tabelle):
            cur.execute(
                sql.SQL(
                    "select setval(pg_get_serial_sequence(%s, %s), "
                    "coalesce(max({col}), 0) + 1, false) "
                    "from public.{tab}"
                ).format(
                    col=sql.Identifier(colonna),
                    tab=sql.Identifier(tabella),
                ),
                (f'public."{tabella}"', colonna),
            )


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")

    parser = argparse.ArgumentParser(description="Ripristina un backup Supabase.")
    parser.add_argument("--input", required=True, help="Percorso di .zip o cartella.")
    parser.add_argument(
        "--schema", action="store_true",
        help="Applica prima schema.sql (tabelle/indici/FK/RLS) del backup.",
    )
    parser.add_argument(
        "--yes", action="store_true", help="Non chiedere conferma.",
    )
    args = parser.parse_args()

    cartella, tmp = estrai_cartella(Path(args.input).expanduser().resolve())
    try:
        manifest = leggi_manifest(cartella)
        backup = leggi_tabelle(cartella)
        conteggi = {t: len(c["righe"]) for t, c in backup.items()}
        totale = sum(conteggi.values())

        print("=" * 70)
        print("RIPRISTINO BACKUP SUPABASE")
        print("=" * 70)
        print(f"Backup del:   {manifest.get('creato_utc', '?')}")
        print(f"Provenienza:  {manifest.get('database', '?')}")
        print(f"Destinazione: {describe_db_url(SUPABASE_DB_URL)}")
        print(f"Tabelle: {len(backup)}   Righe: {totale}")
        print()
        print("ATTENZIONE: le tabelle del backup verranno SVUOTATE e riscritte.")
        if not args.yes:
            risposta = input("Scrivi SI per continuare: ").strip().upper()
            if risposta != "SI":
                print("Annullato.")
                return 1

        conn = get_connection()
        try:
            if args.schema:
                schema_file = cartella / "schema.sql"
                if not schema_file.exists():
                    raise SystemExit("schema.sql assente nel backup.")
                print("Applico schema.sql...")
                with conn.cursor() as cur:
                    cur.execute(schema_file.read_text(encoding="utf-8"))
                conn.commit()

            esistenti = tabelle_esistenti(conn)
            mancanti = [t for t in backup if t not in esistenti]
            # Una tabella assente ma vuota nel backup non ha nulla da
            # ripristinare (es. le vecchie `appuntamenti`): la saltiamo.
            # Se invece conteneva righe, fermarsi è l'unica scelta sicura.
            con_dati = [t for t in mancanti if backup[t]["righe"]]
            if con_dati:
                raise SystemExit(
                    "Tabelle mancanti nel database: "
                    + ", ".join(con_dati)
                    + ".\nEsegui prima `python create_tables.py` oppure "
                    "rilancia con --schema."
                )
            for tabella in mancanti:
                print(f"  Avviso: tabella assente ma vuota nel backup, "
                      f"saltata: {tabella}")
                backup.pop(tabella)

            ripristina(conn, backup)
            conn.commit()
        except Exception:
            conn.rollback()
            raise
        finally:
            conn.close()

        print("-" * 70)
        print(f"Ripristinate {len(backup)} tabelle, {totale} righe.")
        return 0
    finally:
        if tmp is not None:
            tmp.cleanup()


if __name__ == "__main__":
    sys.exit(main())
