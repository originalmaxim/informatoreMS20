-- Tabella dei periodi in cui NON si lavora (ferie, festivi, chiusure).
--
-- `create_tables.py` la crea già, ma per un database Supabase esistente
-- conviene poterla incollare a mano nel SQL Editor, come per
-- `add_annotazioni.sql`. Idempotente.
--
-- Gli intervalli valgono per TUTTI i medici. Lo scheduler li salta: nei giorni
-- coperti non propone appuntamenti. Le date sono giorni interi
-- ('YYYY-MM-DD'), la fine è inclusa.

create table if not exists public.periodi_non_lavorativi (
  "id"          text primary key,
  "dataInizio"  text not null,
  "dataFine"    text not null,
  "descrizione" text,
  "updatedAt"   timestamptz not null default now()
);

-- Se la tabella esisteva già senza la colonna di audit (es. creata a mano),
-- la si aggiunge ora.
alter table public.periodi_non_lavorativi
  add column if not exists "updatedAt" timestamptz not null default now();

drop trigger if exists "trg_periodi_non_lavorativi_updated_at"
  on public.periodi_non_lavorativi;
create trigger "trg_periodi_non_lavorativi_updated_at"
  before update on public.periodi_non_lavorativi
  for each row when (old is distinct from new)
  execute function public.set_updated_at();

-- RLS: stessa policy delle altre tabelle dell'app.
alter table public.periodi_non_lavorativi enable row level security;
drop policy if exists "authenticated_all" on public.periodi_non_lavorativi;
create policy "authenticated_all" on public.periodi_non_lavorativi
  for all to authenticated using (true) with check (true);

grant all on public.periodi_non_lavorativi to authenticated, service_role;

-- Realtime: senza l'aggiunta alla publication gli eventi non arrivano (e non
-- c'è alcun errore). Idempotente: l'alter fallisce se la tabella è già in
-- publication, quindi si controlla prima.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'periodi_non_lavorativi'
  ) then
    alter publication supabase_realtime
      add table public.periodi_non_lavorativi;
  end if;
end $$;

notify pgrst, 'reload schema';
