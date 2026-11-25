-- Foreign key ON DELETE RESTRICT per informatoreMS20
-- Idempotente: rieseguibile. Incollare nel SQL Editor di Supabase.
-- Prima di eseguire: nessun riferimento orfano (verificato con
--   integration_test/fk_diagnostica_test.dart).
--
-- PostgreSQL NON crea automaticamente un indice sulla colonna che
-- dichiara la foreign key (a differenza di MySQL): gli indici sotto
-- sono necessari, altrimenti ogni DELETE sul padre scansiona la figlia.

-- Indici sulle colonne referenzianti

create index if not exists idx_distretti_codiceasl on public."distretti" ("codiceAsl");
create index if not exists idx_medici_specializzazione on public."medici" ("specializzazioneId");
create index if not exists idx_fasce_idmedico on public."fasceOrarie" ("idMedico");
create index if not exists idx_fasce_distretto on public."fasceOrarie" ("distrettoId");
create index if not exists idx_fasce_zona on public."fasceOrarie" ("zonaId");
create index if not exists idx_fasce_area on public."fasceOrarie" ("idArea");
create index if not exists idx_calendario_medico on public."calendario_appuntamenti" ("medicoId");
create index if not exists idx_calendario_fascia on public."calendario_appuntamenti" ("fasciaOrariaId");

-- Vincoli

alter table public."distretti" drop constraint if exists "fk_distretti_codiceAsl";
alter table public."distretti" add constraint "fk_distretti_codiceAsl" foreign key ("codiceAsl") references public."asl" ("codice") on delete restrict;
alter table public."medici" drop constraint if exists "fk_medici_specializzazioneId";
alter table public."medici" add constraint "fk_medici_specializzazioneId" foreign key ("specializzazioneId") references public."specializzazioni" ("id") on delete restrict;
alter table public."fasceOrarie" drop constraint if exists "fk_fasceOrarie_idMedico";
alter table public."fasceOrarie" add constraint "fk_fasceOrarie_idMedico" foreign key ("idMedico") references public."medici" ("id") on delete restrict;
alter table public."fasceOrarie" drop constraint if exists "fk_fasceOrarie_distrettoId";
alter table public."fasceOrarie" add constraint "fk_fasceOrarie_distrettoId" foreign key ("distrettoId") references public."distretti" ("codice") on delete restrict;
alter table public."fasceOrarie" drop constraint if exists "fk_fasceOrarie_zonaId";
alter table public."fasceOrarie" add constraint "fk_fasceOrarie_zonaId" foreign key ("zonaId") references public."zone" ("id") on delete restrict;
alter table public."fasceOrarie" drop constraint if exists "fk_fasceOrarie_idArea";
alter table public."fasceOrarie" add constraint "fk_fasceOrarie_idArea" foreign key ("idArea") references public."aree" ("id") on delete restrict;
alter table public."calendario_appuntamenti" drop constraint if exists "fk_calendario_appuntamenti_medicoId";
alter table public."calendario_appuntamenti" add constraint "fk_calendario_appuntamenti_medicoId" foreign key ("medicoId") references public."medici" ("id") on delete restrict;
alter table public."calendario_appuntamenti" drop constraint if exists "fk_calendario_appuntamenti_fasciaOrariaId";
alter table public."calendario_appuntamenti" add constraint "fk_calendario_appuntamenti_fasciaOrariaId" foreign key ("fasciaOrariaId") references public."fasceOrarie" ("id") on delete restrict;
