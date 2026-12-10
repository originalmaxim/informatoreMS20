"""Importa il catalogo prodotti Aquavis nelle tabelle del catalogo.

Uso:
    cd scripts/supabase
    python import_catalogo.py                 # importa sul database di .env
    python import_catalogo.py --dry-run       # analizza il JSON, non scrive
    python import_catalogo.py --file PERCORSO

Il file predefinito è `C:\\Users\\maxim\\Documents\\aquavis\\aquavis\\catalogo.json`;
si può cambiare con `--file` o con la variabile d'ambiente `AQUAVIS_CATALOGO`.

Mappatura (come da specifica):

- `categorie_menu` (top level) -> tabella `categorie.descrizione`;
- ogni voce di `prodotti` -> una riga di `prodotti`:
  `id`, `sku`, `url`, `nome`, `descrizione`, `prezzo`, `disponibile` con lo
  stesso nome; `prezzo_listino` -> `listini`; `in_offerta` -> `offerta`;
  dalla **prima** immagine `url` -> `urlfoto` e `file` -> `pathFoto`;
- `categorie` del prodotto: si prende la **prima** voce che esiste nella
  tabella `categorie` (riserva: la prima voce di `categorie_menu`). Così i
  prodotti il cui primo nome è "Promo Natale" finiscono nella loro categoria
  di menu. Un prodotto che non trova nessuna corrispondenza va nella
  categoria **"senza categoria"**, creata dallo script se manca;
- `attributi` del prodotto -> tabella `attributi` (una riga per `nome`) e
  tabella `varianti` (una riga per ogni voce di `valori`, con lo `sku` del
  prodotto e il `nome` dell'attributo). La chiave `varianti` del JSON **non**
  si usa: la specifica dice attributi -> varianti.

I prodotti con "natale" nello SKU (maiuscole/minuscole indifferenti) sono
saltati per intero: niente riga prodotto e niente varianti.

Idempotenza: categorie per nome, prodotti per `id` (upsert), attributi per
`nome`; le varianti del prodotto vengono cancellate e reinserite, così una
seconda esecuzione non duplica nulla. Gli id espliciti dei prodotti vengono
conservati e la sequenza viene riallineata al massimo dopo l'import.

Lo script adegua da solo le larghezze delle colonne che il catalogo reale
supera (`prodotti.nome` -> text, `attributi.nome`/`varianti.attrib` ->
varchar(20), `varianti.valore` -> varchar(100)). Le tabelle devono però
esistere: prima va lanciato `add_catalogo_prodotti.sql` (o `create_tables.py`).
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path
from typing import Any

from config import SUPABASE_DB_URL, describe_db_url, get_connection

DEFAULT_CATALOGO = Path(
    r"C:\Users\maxim\Documents\aquavis\aquavis\catalogo.json"
)

TABELLE = ("categorie", "prodotti", "attributi", "varianti")

# Categoria di riserva per i prodotti il cui nome di categoria non è in
# `categorie_menu` (nel catalogo attuale: i quattro articoli "New"). Non
# nasce dal JSON: la crea l'import se manca.
CATEGORIA_FALLBACK = "senza categoria"

UPSERT_PRODOTTO = """
    insert into public.prodotti (
      "id", "sku", "nome", "descrizione", "idcateg", "offerta",
      "listini", "prezzo", "disponibile", "url", "urlfoto", "pathFoto"
    )
    values (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
    on conflict ("id") do update set
      "sku"         = excluded."sku",
      "nome"        = excluded."nome",
      "descrizione" = excluded."descrizione",
      "idcateg"     = excluded."idcateg",
      "offerta"     = excluded."offerta",
      "listini"     = excluded."listini",
      "prezzo"      = excluded."prezzo",
      "disponibile" = excluded."disponibile",
      "url"         = excluded."url",
      "urlfoto"     = excluded."urlfoto",
      "pathFoto"    = excluded."pathFoto"
"""


def _testo(valore: Any) -> str | None:
    """Stringa ripulita, oppure None per vuoti/nulli."""
    if valore is None:
        return None
    testo = str(valore).strip()
    return testo or None


def prepara_dati(catalogo: dict) -> dict:
    """Trasforma il JSON in ciò che serve all'import (nessuna scrittura)."""
    categorie: list[str] = []
    for nome in catalogo.get("categorie_menu") or []:
        nome = _testo(nome)
        if nome and nome not in categorie:
            categorie.append(nome)

    prodotti: list[dict] = []
    saltati: list[str] = []
    attributi: list[str] = []
    righe_varianti = 0

    for voce in catalogo.get("prodotti") or []:
        sku = _testo(voce.get("sku"))
        if not sku:
            continue
        if "natale" in sku.casefold():
            saltati.append(sku)
            continue

        immagini = voce.get("immagini") or []
        prima = immagini[0] if immagini else {}

        attributi_prodotto: list[tuple[str, list[str]]] = []
        for attributo in voce.get("attributi") or []:
            nome = _testo(attributo.get("nome"))
            if not nome:
                continue
            valori = [_testo(v) for v in (attributo.get("valori") or [])]
            valori = [v for v in valori if v]
            if not valori:
                continue
            if nome not in attributi:
                attributi.append(nome)
            attributi_prodotto.append((nome, valori))
            righe_varianti += len(valori)

        prodotti.append(
            {
                "id": int(voce["id"]),
                "sku": sku,
                "nome": _testo(voce.get("nome")) or sku,
                "descrizione": _testo(voce.get("descrizione")),
                "categorie": [
                    c for c in (_testo(v) for v in voce.get("categorie") or [])
                    if c
                ],
                "categorie_menu": [
                    c
                    for c in (
                        _testo(v) for v in voce.get("categorie_menu") or []
                    )
                    if c
                ],
                "prezzo": voce.get("prezzo"),
                "listini": voce.get("prezzo_listino"),
                "offerta": bool(voce.get("in_offerta")),
                "disponibile": bool(voce.get("disponibile")),
                "url": _testo(voce.get("url")),
                "urlfoto": _testo(prima.get("url")),
                "pathFoto": _testo(prima.get("file")),
                "attributi": attributi_prodotto,
            }
        )

    return {
        "categorie": categorie,
        "prodotti": prodotti,
        "saltati": saltati,
        "attributi": attributi,
        "righe_varianti": righe_varianti,
    }


def _id_categoria(cur, nome: str) -> int:
    """Id della categoria con questo nome, creandola se non esiste."""
    cur.execute(
        'select "id" from public.categorie '
        'where "descrizione" = %s order by "id" limit 1',
        (nome,),
    )
    riga = cur.fetchone()
    if riga is not None:
        return riga[0]
    cur.execute(
        'insert into public.categorie ("descrizione") values (%s) '
        'returning "id"',
        (nome,),
    )
    return cur.fetchone()[0]


def scegli_id_categoria(prodotto: dict, id_per_nome: dict[str, int]) -> int | None:
    """Id della prima categoria del prodotto che esiste in tabella.

    Si guarda prima `categorie` (la specifica dice "la prima riga"), poi
    `categorie_menu` come riserva: i kit "Promo Natale" hanno il primo nome
    fuori catalogo ma una categoria di menu valida.
    """
    for chiave in ("categorie", "categorie_menu"):
        for nome in prodotto[chiave]:
            if nome in id_per_nome:
                return id_per_nome[nome]
    return None


def verifica_tabelle(cur) -> None:
    cur.execute(
        "select tablename from pg_tables "
        "where schemaname = 'public' and tablename = any(%s)",
        (list(TABELLE),),
    )
    presenti = {riga[0] for riga in cur.fetchall()}
    mancanti = [t for t in TABELLE if t not in presenti]
    if mancanti:
        raise SystemExit(
            "Tabelle mancanti: " + ", ".join(mancanti) + ".\n"
            "Esegui prima scripts/supabase/add_catalogo_prodotti.sql nel "
            "SQL Editor di Supabase (oppure create_tables.py)."
        )


def adatta_schema(cur) -> None:
    """Adegua le larghezze alle esigenze reali del catalogo.

    Sono `alter` idempotenti: su un database già allineato non cambiano nulla.
    La foreign key `varianti.attrib` va tolta e rimessa attorno al cambio di
    tipo della colonna referenziata (`attributi.nome`).
    """
    cur.execute(
        'alter table public.varianti '
        'drop constraint if exists "fk_varianti_attrib"'
    )
    cur.execute('alter table public.prodotti alter column "nome" type text')
    cur.execute(
        'alter table public.attributi alter column "nome" type varchar(20)'
    )
    cur.execute(
        'alter table public.varianti alter column "attrib" type varchar(20)'
    )
    cur.execute(
        'alter table public.varianti alter column "valore" type varchar(100)'
    )
    cur.execute(
        'alter table public.varianti add constraint "fk_varianti_attrib" '
        'foreign key ("attrib") references public.attributi ("nome") '
        "on delete restrict"
    )


def importa(conn, dati: dict) -> dict:
    """Scrive tutto in una transazione. Ritorna il riepilogo."""
    with conn.transaction():
        with conn.cursor() as cur:
            verifica_tabelle(cur)
            adatta_schema(cur)

            # Categorie: per nome (niente vincolo di unicità in tabella, si
            # cerca prima). Gli id li assegna la sequenza.
            id_per_nome: dict[str, int] = {
                nome: _id_categoria(cur, nome) for nome in dati["categorie"]
            }
            # Categoria di riserva: esiste sempre, anche se nessun prodotto la
            # usa, così è selezionabile dall'app.
            id_fallback = _id_categoria(cur, CATEGORIA_FALLBACK)

            for nome in dati["attributi"]:
                cur.execute(
                    'insert into public.attributi ("nome") values (%s) '
                    'on conflict ("nome") do nothing',
                    (nome,),
                )

            categoria_fallback: list[str] = []
            for prodotto in dati["prodotti"]:
                idcateg = scegli_id_categoria(prodotto, id_per_nome)
                if idcateg is None:
                    idcateg = id_fallback
                    categoria_fallback.append(prodotto["sku"])

                cur.execute(
                    UPSERT_PRODOTTO,
                    (
                        prodotto["id"],
                        prodotto["sku"],
                        prodotto["nome"],
                        prodotto["descrizione"],
                        idcateg,
                        prodotto["offerta"],
                        prodotto["listini"],
                        prodotto["prezzo"],
                        prodotto["disponibile"],
                        prodotto["url"],
                        prodotto["urlfoto"],
                        prodotto["pathFoto"],
                    ),
                )

                # Varianti: si riparte pulito per questo SKU, così una seconda
                # esecuzione non duplica righe.
                cur.execute(
                    'delete from public.varianti where "sku" = %s',
                    (prodotto["sku"],),
                )
                for nome_attributo, valori in prodotto["attributi"]:
                    for valore in valori:
                        cur.execute(
                            'insert into public.varianti ("sku", "attrib", '
                            '"valore") values (%s, %s, %s)',
                            (prodotto["sku"], nome_attributo, valore),
                        )

            # Gli id espliciti sono più bassi della sequenza (che parte da 1):
            # senza setval i prossimi insert del database riuserebbero gli id.
            cur.execute('select coalesce(max("id"), 0) from public.prodotti')
            massimo = cur.fetchone()[0]
            if massimo:
                cur.execute(
                    "select setval("
                    "pg_get_serial_sequence('public.prodotti', 'id'), %s, true)",
                    (massimo,),
                )

    return {
        "categorie": len(id_per_nome) + 1,
        "attributi": len(dati["attributi"]),
        "prodotti": len(dati["prodotti"]),
        "varianti": dati["righe_varianti"],
        "categoria_fallback": categoria_fallback,
    }


def stampa_dry_run(dati: dict) -> None:
    print("DRY RUN: nessuna scrittura sul database.")
    print(f"Categorie ({len(dati['categorie'])}): "
          + ", ".join(dati["categorie"]))
    print(f"Attributi ({len(dati['attributi'])}): "
          + ", ".join(dati["attributi"]))
    print(f"Prodotti da importare: {len(dati['prodotti'])}")
    if dati["saltati"]:
        print("Saltati (sku con 'natale'): " + ", ".join(dati["saltati"]))
    print(f"Righe varianti: {dati['righe_varianti']}")
    senza = [
        p["sku"]
        for p in dati["prodotti"]
        if not any(
            n in dati["categorie"]
            for n in p["categorie"] + p["categorie_menu"]
        )
    ]
    if senza:
        print(
            f"Prodotti senza categoria (-> '{CATEGORIA_FALLBACK}'): "
            + ", ".join(senza)
        )


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Importa il catalogo Aquavis in Supabase."
    )
    parser.add_argument(
        "--file",
        default=os.getenv("AQUAVIS_CATALOGO") or str(DEFAULT_CATALOGO),
        help="percorso del catalogo.json",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="analizza il JSON e mostra cosa importa, senza toccare il DB",
    )
    args = parser.parse_args()

    percorso = Path(args.file).expanduser()
    if not percorso.is_file():
        raise SystemExit(f"Catalogo non trovato: {percorso}")

    with percorso.open(encoding="utf-8") as f:
        catalogo = json.load(f)

    dati = prepara_dati(catalogo)
    print(f"Catalogo: {percorso}")
    print(f"Prodotti nel file: {len(catalogo.get('prodotti') or [])}")

    if args.dry_run:
        stampa_dry_run(dati)
        return

    print("Connessione a Supabase...")
    with get_connection() as conn:
        print(f"Connesso a {describe_db_url(SUPABASE_DB_URL)}")
        riepilogo = importa(conn, dati)

    print("Import completato.")
    print(f"Categorie: {riepilogo['categorie']} | "
          f"Attributi: {riepilogo['attributi']} | "
          f"Prodotti: {riepilogo['prodotti']} | "
          f"Varianti: {riepilogo['varianti']}")
    if dati["saltati"]:
        print("Saltati: " + ", ".join(dati["saltati"]))
    if riepilogo["categoria_fallback"]:
        print(
            f"Assegnati a '{CATEGORIA_FALLBACK}': "
            + ", ".join(riepilogo["categoria_fallback"])
        )


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        sys.exit(130)
