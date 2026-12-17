# AQUAVIS (informatoreMS20)

App Flutter per il calendario di un informatore medico scientifico: anagrafica medici, zone/aree,
calendario degli appuntamenti generato per periodicità, storico, report, catalogo prodotti.
Il nome visibile all'utente è **AQUAVIS**; il nome del pacchetto resta `informatoreMS20`.

Questo progetto è una copia di lavoro di `informatoreMS`
(snapshot del commit `88d7e7c`), separata per proseguire lo sviluppo su un repository autonomo.

## Stato della configurazione

- **Backend**: Supabase (PostgREST + Auth + Realtime). La migrazione dati Firestore → Supabase è
  già stata fatta con gli script in `scripts/supabase/`.
- **Configurazione app**: URL del progetto fisso in `lib/core/config/supabase_config.dart`; la
  chiave pubblica va in `env.json` (copia di `env.example.json`, ignorato da git) e si passa con
  `--dart-define-from-file=env.json`. In pratica: `Copy-Item env.example.json env.json`, incolla la
  chiave, poi `.\run.ps1` (oppure `flutter build apk --dart-define-from-file=env.json`).
- **Offline**: su mobile/desktop cache e coda su SQLite (letture dalla cache, scritture accodate e
  inviate al ritorno della rete). Su **web** non c'è persistenza locale: solo online, con errori
  espliciti. Gli aggiornamenti in tempo reale (Realtime) funzionano anche su web.
- **Realtime**: è un miglioramento, non un requisito di correttezza. Se la publication
  `supabase_realtime` non è configurata, l'app funziona con letture su richiesta e coda.

## Comandi

```bash
flutter pub get
flutter analyze
flutter test
# avvio: la chiave sta in env.json (vedi sopra), non va digitata
.\run.ps1
flutter build web --dart-define-from-file=env.json
flutter build apk --debug
```

## Struttura

```
lib/
  core/          modelli, costanti, configurazione Supabase
  data/          store (cache+coda), sync, repository Supabase, errori tipizzati
  domain/        scheduler del calendario, usecase
  presentation/  provider Riverpod, schermate, widget
scripts/         utilità Python (import Excel, migrazione Supabase, backup, export)
docs/            documentazione per esteso (prodotto, architettura, database, UI, roadmap…)
test/            test unitari e di regressione
```

## Documentazione

`CLAUDE.md` contiene le regole sempre valide e l'indice della documentazione. Il dettaglio sta in
`docs/`:

- `docs/PRODUCT.md` — cosa fa l'app.
- `docs/ARCHITECTURE.md` — come è organizzata e quali invarianti non vanno violate.
- `docs/DATABASE.md` — tabelle, relazioni, RLS, realtime, script di migrazione.
- `docs/DESIGN_SYSTEM.md` — marchio, colori, tipografia, componenti.
- `docs/ROADMAP.md` — fatto, da fare e deciso di non fare.
- `docs/TESTING.md` — cosa protegge ogni test.
- `docs/DEPLOY.md` — build, deploy web e PWA.

La migrazione Firebase → Supabase è conclusa; il piano storico è in `docs/archive/`.
