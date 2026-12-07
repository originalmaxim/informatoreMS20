-- Colonna "disattivato" sulla tabella medici.
--
-- `create_tables.py` la crea già (CREATE per i database nuovi e
-- `add column if not exists` per quelli esistenti), ma per un database Supabase
-- già in uso conviene poterla incollare a mano nel SQL Editor, come
-- `add_annotazioni.sql`.
--
-- Significato:
-- - `disattivato = false` (default): medico attivo. In Pianifica si propone
--   se ha almeno una fascia attiva; se ha tutte le fasce disattive non viene
--   proposto, ma resta selezionabile per un appuntamento manuale.
-- - `disattivato = true`: medico spento. Non si propone in Pianifica e non
--   compare tra i medici selezionabili in "Nuovo appuntamento" (Pianifica,
--   Gestisci, Calendario). Gli appuntamenti già esistenti restano visibili:
--   si nasconde il medico, non la storia.
--
-- NON è la stessa cosa di `fasceOrarie.isFittizia` (fascia disattivata):
-- quello spegne una singola fascia, questo spegne tutto il medico.
--
-- Idempotente: `add column if not exists` non fallisce se la colonna c'è già.
-- Dopo il DDL va forzato il reload dello schema PostgREST, altrimenti il
-- client continua a vedere la cache vecchia e l'upsert della colonna viene
-- rifiutato con "column ... does not exist".

alter table public."medici"
  add column if not exists "disattivato" boolean not null default false;

-- Indice: la lista Medici filtra per attivi/disattivati.
create index if not exists "idx_medici_disattivato"
  on public."medici" ("disattivato");

notify pgrst, 'reload schema';
