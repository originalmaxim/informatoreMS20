-- Colonna "updatedAt" gestita dal server, su tutte le tabelle dell'app.
-- Idempotente: rieseguibile. Incollare nel SQL Editor di Supabase.
--
-- Equivalente SQL di `updated_at_statements()` in create_tables.py: se cambi
-- uno dei due, allinea l'altro.
--
-- Semantica: il valore lo scrive SEMPRE il database, mai il client.
--   INSERT -> default now()
--   UPDATE -> trigger `before update` (sovrascrive qualunque valore inviato)
-- L'app non la scrive (i modelli non la mettono in toJson) ma la legge:
-- `CalendarioAppuntamento` la espone come `ultimaScrittura` e lo Storico la
-- usa per l'ordinamento "Data inserimento". Resta un metadato di audit, non
-- un campo di dominio: nessuna schermata la modifica.
--
-- Nota PG 11+: `add column ... default now()` non riscrive la tabella
-- (`now()` e' STABLE, quindi vale il fast default): le righe gia' esistenti
-- ricevono tutte l'istante dell'ALTER, senza table rewrite.

-- 1) Funzione trigger: una sola, condivisa da tutte le tabelle.
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new."updatedAt" := now();
  return new;
end;
$$;

-- 2) Colonna + trigger su ogni tabella.
--    I nomi sono camelCase e vanno quotati (vedi create_tables.py).
do $$
declare
  t       text;
  tabelle text[] := array[
    'asl', 'distretti', 'zone', 'specializzazioni',
    'aree', 'medici', 'fasceOrarie', 'calendario_appuntamenti'
  ];
begin
  foreach t in array tabelle loop
    -- Se una tabella non esiste, si salta invece di far fallire tutto il blocco.
    if to_regclass(format('public.%I', t)) is null then
      raise notice 'tabella public.% assente: saltata', t;
      continue;
    end if;

    execute format(
      'alter table public.%I '
      'add column if not exists "updatedAt" timestamptz not null default now()',
      t
    );

    -- `create trigger` non ha `if not exists`: l'idempotenza si ottiene
    -- con `drop trigger if exists` prima di ogni create.
    execute format(
      'drop trigger if exists %I on public.%I',
      'trg_' || t || '_updated_at', t
    );
    -- `when (old is distinct from new)`: il timestamp cambia solo se la riga
    -- cambia davvero, come `ON UPDATE` di MySQL. Un UPDATE che riscrive gli
    -- stessi valori non lo tocca. Al momento della valutazione NEW contiene
    -- ancora il valore proposto dal client, quindi il confronto non si
    -- auto-invalida.
    execute format(
      'create trigger %I before update on public.%I '
      'for each row when (old is distinct from new) '
      'execute function public.set_updated_at()',
      'trg_' || t || '_updated_at', t
    );
  end loop;
end $$;

-- 3) PostgREST memorizza in cache lo schema: forziamo il reload dopo il DDL.
notify pgrst, 'reload schema';

-- Verifica: devono uscire 8 righe, tutte not null con default now().
select table_name,
       column_name,
       data_type,
       column_default,
       is_nullable
from information_schema.columns
where table_schema = 'public'
  and column_name = 'updatedAt'
order by table_name;
