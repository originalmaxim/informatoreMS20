-- Trova e (facoltativamente) cancella gli appuntamenti inseriti due volte.
--
-- Un doppio tap su "Conferma" nella finestra di dettaglio creava due righe con
-- id diversi ma medico, data e ora identici: in lista (e nel calendario) si
-- vedevano due volte. Il codice ora riusa lo stesso id per la riga nuova, ma
-- le righe già scritte restano. Questo script è in due tempi, di proposito.
--
-- 1) ESEGUI SOLO LA PARTE "A" — mostra i gruppi di duplicati.
--    Controlla l'elenco: sono righe con lo stesso medico nello stesso giorno
--    e alla stessa ora. È da tenere conto che in un giorno un medico può
--    avere più appuntamenti a orari diversi: qui si confronta anche l'ora.
--
-- 2) SE (E SOLO SE) l'elenco è quello che ti aspetti, esegui la parte "B"
--    per cancellare, di ogni gruppo, tutte le righe tranne quella con l'id
--    più piccolo (la prima inserita).
--
-- L'id è `text` e gli id nuovi sono uuid: "più piccolo" è un ordine
-- alfabetico, sufficiente per tenere una riga sola per gruppo. Non importa
-- quale resta: sono identiche.

-- ──────────────────────────────────────────────────────────────────────────
-- A) ELENCO (sola lettura)
-- ──────────────────────────────────────────────────────────────────────────
with gruppi as (
  select
    "medicoId",
    "data",
    count(*)                     as righe,
    array_agg("id" order by "id") as ids
  from public.calendario_appuntamenti
  where "stato" <> 'proposto'
  group by "medicoId", "data"
  having count(*) > 1
)
select *
from gruppi
order by "righe" desc, "medicoId", "data";

-- ──────────────────────────────────────────────────────────────────────────
-- B) CANCELLAZIONE (scommenta ed esegui SOLO dopo aver controllato la parte A)
-- ──────────────────────────────────────────────────────────────────────────
-- Esegui lo stesso raggruppamento e cancella ogni riga del gruppo tranne la
-- prima. È volontariamente distruttivo: non c'è un "annulla", la riga sparisce
-- (l'id resta solo qui, nell'elenco della parte A, se l'hai salvato).
--
-- with gruppi as (
--   select
--     array_agg("id" order by "id") as ids
--   from public.calendario_appuntamenti
--   where "stato" <> 'proposto'
--   group by "medicoId", "data"
--   having count(*) > 1
-- ),
-- da_cancellare as (
--   select unnest(ids[2:]) as id from gruppi
-- )
-- delete from public.calendario_appuntamenti c
-- using da_cancellare d
-- where c."id" = d.id;
