"""Esporta in Excel medici e fasce orarie da Supabase.

Una riga per fascia; un medico con più fasce compare su più righe con
l'anagrafica ripetuta, così ogni riga è autosufficiente per un UPDATE.
Un medico senza fasce ha comunque una riga (colonne fascia vuote).

Colonne (l'ordine è un contratto: chi rilegge il foglio si aspetta questo):

    Medico | Nr. Distretto | Distretto | Zona | Area | Struttura | Indirizzo |
    Medico disattivato | Fascia nr | Fascia inizio | Fascia fine | Giorni |
    Fascia disattivata | Periodicità (giorni) | Annotazioni medico |
    Telefono | Prodotti | Durata visita (min) | ID Medico | ID Fascia

La specializzazione NON è più esportata: non serve al foglio di lavoro.

Formattazione: intestazione in grassetto su sfondo, prima riga BLOCCATA,
righe a bande alternate al cambio di medico, larghezze di colonna ragionate.

Uso (dalla cartella scripts/supabase, con .env già compilato):

    python export_medici_fasce.py
    python export_medici_fasce.py --output mio_file.xlsx
"""
from __future__ import annotations

import argparse
import sys
from datetime import datetime
from pathlib import Path

from openpyxl import Workbook
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.utils import get_column_letter

from config import get_connection


HEADERS = [
    "Medico",
    "Nr. Distretto",
    "Distretto",
    "Zona",
    "Area",
    "Struttura",
    "Indirizzo",
    "Medico disattivato",
    "Fascia nr",
    "Fascia inizio",
    "Fascia fine",
    "Giorni",
    "Fascia disattivata",
    "Periodicità (giorni)",
    "Annotazioni medico",
    "Telefono",
    "Prodotti",
    "Durata visita (min)",
    "ID Medico",
    "ID Fascia",
]

# Indici 0-based delle colonne, per non sbagliare l'ordine nel resto del file.
COL_MEDICO = 0
COL_DISTRETTO_NR = 1
COL_DISTRETTO = 2
COL_ZONA = 3
COL_AREA = 4
COL_STRUTTURA = 5
COL_INDIRIZZO = 6
COL_MEDICO_DISATTIVATO = 7
COL_FASCIA_NR = 8
COL_FASCIA_INIZIO = 9
COL_FASCIA_FINE = 10
COL_GIORNI = 11
COL_FASCIA_DISATTIVATA = 12
COL_PERIODICITA = 13
COL_ANNOTAZIONI = 14
COL_TELEFONO = 15
COL_PRODOTTI = 16
COL_DURATA = 17
COL_ID_MEDICO = 18
COL_ID_FASCIA = 19

WIDTHS = {
    COL_MEDICO: 30,
    COL_DISTRETTO_NR: 12,
    COL_DISTRETTO: 28,
    COL_ZONA: 20,
    COL_AREA: 20,
    COL_STRUTTURA: 24,
    COL_INDIRIZZO: 32,
    COL_MEDICO_DISATTIVATO: 12,
    COL_FASCIA_NR: 10,
    COL_FASCIA_INIZIO: 12,
    COL_FASCIA_FINE: 12,
    COL_GIORNI: 18,
    COL_FASCIA_DISATTIVATA: 12,
    COL_PERIODICITA: 12,
    COL_ANNOTAZIONI: 34,
    COL_TELEFONO: 22,
    COL_PRODOTTI: 28,
    COL_DURATA: 12,
    COL_ID_MEDICO: 38,
    COL_ID_FASCIA: 38,
}

GIORNI_ABBREVIAZIONI = {
    "lunedi": "Lun",
    "martedi": "Mar",
    "mercoledi": "Mer",
    "giovedi": "Gio",
    "venerdi": "Ven",
    "sabato": "Sab",
    "domenica": "Dom",
}

# Ordine dei giorni nel foglio, indipendente da quello di inserimento.
GIORNI_ORDINE = ["lunedi", "martedi", "mercoledi", "giovedi", "venerdi", "sabato", "domenica"]


def orario(minuti: int | None) -> str:
    if minuti is None:
        return ""
    h = int(minuti) // 60
    m = int(minuti) % 60
    return f"{h:02d}:{m:02d}"


def giorni_fascia(giorni) -> str:
    """'Tutti' se la fascia vale sempre, altrimenti 'Lun, Mer'."""
    if not giorni:
        return "Tutti"
    if isinstance(giorni, str):
        # A volte la colonna arriva come stringa tipo "{lunedi,martedi}"
        testo = giorni.strip("{}")
        giorni = [g.strip() for g in testo.split(",") if g.strip()]
    presenti = {str(g).lower() for g in giorni}
    return ", ".join(
        GIORNI_ABBREVIAZIONI[g] for g in GIORNI_ORDINE if g in presenti
    )


def nome_pulito(valore) -> str:
    """Riduce a spazi singoli i nomi pieni di a capo.

    In tabella i nomi dei distretti ne contengono davvero: "CASERTA" e
    "CAIAZZO" su due righe, e alcuni finiscono con un a capo finale. Nel
    foglio i ritorni a capo non si vedono, quindi diventano spazi.
    """
    return " ".join(str(valore).split()) if valore else ""


def carica_dati(conn):
    """Legge medici, fasce, distretti, zone, aree in una passata."""
    with conn.cursor() as cur:
        cur.execute(
            """
            select id, nome, "specializzazioneId", "periodicitaGiorni",
                   annotazioni, telefono, prodotti,
                   coalesce(disattivato, false) as disattivato
            from medici
            order by lower(nome)
            """
        )
        medici = cur.fetchall()

        cur.execute(
            """
            select id, "idMedico", nr, "minutiInizio", "minutiFine",
                   "giorniSettimana", "distrettoId", "zonaId", "idArea",
                   struttura, indirizzo, "tempoVisitaMinuti",
                   coalesce("isFittizia", false) as is_fittizia,
                   coalesce(deleted, false) as deleted
            from "fasceOrarie"
            order by "idMedico", nr
            """
        )
        fasce = cur.fetchall()

        # Nel foglio va il NOME, non la descrizione: sono due colonne distinte
        # (`descrizione` è il testo lungo usato dall'anagrafica). Fallback sul
        # `descrizione`/`Area` solo per le righe in cui il nome è ancora vuoto,
        # come fa l'app (`Distretto.etichetta`, `Area.etichetta`).
        cur.execute(
            'select codice, "nrDistretto", '
            "coalesce(nullif(trim(nome), ''), descrizione) "
            "from distretti"
        )
        distretti = {}
        distretti_nr = {}
        for codice, nr, nome in cur.fetchall():
            distretti[codice] = nome_pulito(nome)
            distretti_nr[codice] = nr

        cur.execute('select id, nome from zone')
        zone = {r[0]: r[1] for r in cur.fetchall()}

        # Le aree hanno il nome breve in "Nome" e la descrizione estesa in
        # "Area" (maiuscole, retaggio Firestore).
        cur.execute(
            'select id, coalesce(nullif(trim("Nome"), \'\'), "Area") from aree'
        )
        aree = {r[0]: nome_pulito(r[1]) for r in cur.fetchall()}

    return medici, fasce, distretti, distretti_nr, zone, aree


def scrivi_excel(
    medici, fasce, distretti, distretti_nr, zone, aree, output: Path
) -> int:
    wb = Workbook()
    ws = wb.active
    ws.title = "Medici"

    stile_intestazione = dict(
        font=Font(bold=True, color="FFFFFF"),
        fill=PatternFill("solid", fgColor="006A65"),
        alignment=Alignment(horizontal="center", vertical="center", wrap_text=True),
    )
    banda_chiara = PatternFill("solid", fgColor="FFFFFF")
    banda_scura = PatternFill("solid", fgColor="F1F5F4")

    for c, header in enumerate(HEADERS, start=1):
        cell = ws.cell(row=1, column=c, value=header)
        cell.font = stile_intestazione["font"]
        cell.fill = stile_intestazione["fill"]
        cell.alignment = stile_intestazione["alignment"]

    for col, larghezza in WIDTHS.items():
        ws.column_dimensions[get_column_letter(col + 1)].width = larghezza

    # Fasce per medico, solo quelle non soft-deleted.
    fasce_per_medico: dict[str, list] = {}
    for f in fasce:
        if f[13]:  # deleted
            continue
        fasce_per_medico.setdefault(f[1], []).append(f)
    for lista in fasce_per_medico.values():
        lista.sort(key=lambda f: f[2] or 0)  # nr

    riga = 2
    for indice, m in enumerate(medici):
        (
            id_medico, nome, _spec_id, periodicita,
            annotazioni, telefono, prodotti, disattivato,
        ) = m

        # Banda alternata AL CAMBIO DI MEDICO: tutte le righe di un medico
        # hanno lo stesso sfondo, il successivo parte con l'altro.
        banda = banda_chiara if indice % 2 == 0 else banda_scura

        def scrivi(fascia) -> None:
            nonlocal riga
            valori = [""] * len(HEADERS)
            valori[COL_MEDICO] = nome or ""
            valori[COL_MEDICO_DISATTIVATO] = "SI" if disattivato else "NO"
            valori[COL_PERIODICITA] = str(periodicita or "")
            valori[COL_ANNOTAZIONI] = annotazioni or ""
            valori[COL_TELEFONO] = telefono or ""
            valori[COL_PRODOTTI] = prodotti or ""
            valori[COL_ID_MEDICO] = id_medico

            if fascia is not None:
                (
                    id_fascia, _id_medico_f, nr, min_inizio, min_fine,
                    giorni, distretto_id, zona_id, id_area,
                    struttura, indirizzo, durata, is_fittizia, _deleted,
                ) = fascia
                nr_distretto = distretti_nr.get(distretto_id)
                valori[COL_DISTRETTO_NR] = (
                    str(nr_distretto) if nr_distretto is not None else ""
                )
                valori[COL_DISTRETTO] = distretti.get(
                    distretto_id, str(distretto_id or "")
                )
                valori[COL_ZONA] = zone.get(zona_id, zona_id or "")
                valori[COL_AREA] = aree.get(id_area, id_area or "") if id_area else ""
                valori[COL_STRUTTURA] = struttura or ""
                valori[COL_INDIRIZZO] = indirizzo or ""
                valori[COL_FASCIA_NR] = str(nr if nr is not None else "")
                valori[COL_FASCIA_INIZIO] = orario(min_inizio)
                valori[COL_FASCIA_FINE] = orario(min_fine)
                valori[COL_GIORNI] = giorni_fascia(giorni)
                valori[COL_FASCIA_DISATTIVATA] = "SI" if is_fittizia else "NO"
                valori[COL_DURATA] = str(durata) if durata is not None else ""
                valori[COL_ID_FASCIA] = id_fascia

            for c, valore in enumerate(valori, start=1):
                cell = ws.cell(row=riga, column=c, value=valore)
                cell.fill = banda
            riga += 1

        sue = fasce_per_medico.get(id_medico)
        if not sue:
            scrivi(None)
        else:
            for fascia in sue:
                scrivi(fascia)

    # Prima riga bloccata: lo scorrimento parte dalla riga 2.
    ws.freeze_panes = "A2"
    ws.auto_filter.ref = f"A1:{get_column_letter(len(HEADERS))}{riga - 1}"

    wb.save(output)
    return riga - 2


def main() -> int:
    # La console Windows può essere cp1252 e non codificare "→": senza questo,
    # lo script si fermerebbe con UnicodeEncodeError al primo print.
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")

    parser = argparse.ArgumentParser(description="Esporta medici e fasce in Excel.")
    parser.add_argument(
        "--output",
        default=None,
        help="Percorso del file .xlsx (default: medici_fasce_<timestamp>.xlsx)",
    )
    args = parser.parse_args()

    print("=" * 70)
    print("ESPORTAZIONE MEDICI E FASCE → EXCEL")
    print("=" * 70)

    conn = get_connection()
    try:
        medici, fasce, distretti, distretti_nr, zone, aree = carica_dati(conn)
    finally:
        conn.close()

    print(f"Medici: {len(medici)}")
    print(f"Fasce: {len(fasce)}")

    output = Path(
        args.output
        or f"medici_fasce_{datetime.now().strftime('%Y%m%d_%H%M%S')}.xlsx"
    )
    righe = scrivi_excel(
        medici, fasce, distretti, distretti_nr, zone, aree, output
    )

    print(f"File salvato: {output.resolve()}")
    print(f"Righe scritte: {righe} (escluso header)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
