-- Colonne aggiunte dopo la creazione iniziale dello schema.
--
-- `create_tables.py` le aggiunge già (con `add column if not exists`), ma per
-- un database Supabase esistente conviene poterle incollare a mano nel SQL
-- Editor, come per `add_updated_at.sql`.
--
-- Idempotente: `add column if not exists` non fallisce se la colonna c'è già.
-- Dopo il DDL va forzato il reload dello schema PostgREST, altrimenti il
-- client continua a vedere la cache vecchia e l'upsert della colonna viene
-- rifiutato con "column ... does not exist".

-- Nota libera del singolo appuntamento (distinta da `medici.annotazioni`,
-- che è l'anagrafica del medico).
alter table public."calendario_appuntamenti"
  add column if not exists "annotazioni" text;

notify pgrst, 'reload schema';
