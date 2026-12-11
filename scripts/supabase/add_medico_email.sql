-- Colonna "email" sulla tabella medici.
--
-- `create_tables.py` la crea già (CREATE per i database nuovi e
-- `add column if not exists` per quelli esistenti), ma per un database
-- Supabase già in uso conviene poterla incollare a mano nel SQL Editor, come
-- `add_medici_disattivato.sql`.
--
-- Significato: l'email del medico, facoltativa. Si inserisce SOLO dalla scheda
-- di modifica del medico (è l'unico punto in cui l'app la mostra). La usa il
-- dialogo di invio email della scheda Prodotti: scegliendo un medico, se ha
-- un'email viene proposta nel campo del destinatario; resta comunque possibile
-- scriverla a mano senza scegliere nessun medico.
--
-- Idempotente: `add column if not exists` non fallisce se la colonna c'è già.
-- Dopo il DDL va forzato il reload dello schema PostgREST, altrimenti il
-- client continua a vedere la cache vecchia e l'upsert con la colonna viene
-- rifiutato con "column ... does not exist".

alter table public."medici"
  add column if not exists "email" text;

notify pgrst, 'reload schema';
