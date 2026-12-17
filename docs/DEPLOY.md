# AQUAVIS — Build e deploy

Comandi di avvio e build, deploy web su Firebase Hosting e comportamento PWA. Le regole di
prodotto stanno in [`PRODUCT.md`](PRODUCT.md), il layout web in
[`DESIGN_SYSTEM.md`](DESIGN_SYSTEM.md).

## Avvio e build

La chiave pubblica Supabase sta in `env.json` (ignorato da git), copiato da `env.example.json`,
e si passa con `--dart-define-from-file`: vale per `run` e per le build, i valori restano
incorporati nel compilato.

```powershell
# la prima volta
Copy-Item env.example.json env.json   # poi incolla la chiave

# avvio
.\run.ps1                # dispositivo predefinito
.\run.ps1 -d chrome      # web
.\run.ps1 -d windows     # desktop

# build
.\build-apk.ps1              # APK release universale
.\build-apk.ps1 -Split       # un APK per architettura (più leggeri)
.\build-apk.ps1 -Bundle      # .aab per il Play Store
flutter build web --dart-define-from-file=env.json
```

In VS Code: *Run and Debug* → “Windows (Supabase)” / “Chrome (Supabase)”
(`.vscode/launch.json` già configurato).

## Deploy web

```powershell
.\deploy-web.ps1                     # compila in release e pubblica
.\deploy-web.ps1 -Message "..."      # con un messaggio di release
.\deploy-web.ps1 -SkipBuild          # pubblica il build/web esistente
```

- Progetto: `informatorems20-web` (da `.firebaserc`); sito
  `https://informatorems20-web.web.app`.
- Il deploy passa **sempre** `--project` (letto da `.firebaserc`): la CLI Firebase tiene il
  progetto attivo in una config globale che ha la precedenza su `.firebaserc`, quindi senza il
  flag si rischia di pubblicare altrove. Se il progetto attivo è sbagliato:
  `firebase use <projectId>` dalla radice.
- **Non lanciare `firebase init hosting`**: sovrascrive `firebase.json` e azzera le regole di
  cache. (Alla domanda sulla public directory la risposta corretta sarebbe `build/web`; `n`
  verrebbe preso come nome di cartella e creerebbe una cartella `n/`.)
- **Non cancellare il progetto Firebase `informatorems-784a1`**: gli script di migrazione
  leggono ancora da lì (`scripts/firebase_client.py`, `scripts/supabase/config.py` →
  `FIREBASE_PROJECT_ID`). Il suo sito hosting è stato disattivato (reversibile) il 2026-12-03,
  non eliminato, proprio per conservare progetto e dati.
- La chiave Supabase finisce compilata dentro `main.dart.js` e quindi è pubblicata col sito. È
  pubblica per design: la sicurezza sta nelle policy RLS.

### Regole di cache (`firebase.json`)

- `index.html`, `flutter_bootstrap.js`, `flutter.js`, `main.dart.js`, `version.json`,
  `manifest.json`, `favicon.png` → **`no-cache`**.
- `assets/**` e `icons/**` → `public, max-age=3600`.

Perché: i nomi dei file del build Flutter **non** contengono un hash di versione e
`flutter_bootstrap.js` carica `main.dart.js` senza query string. Con `immutable` o cache lunga
l'URL non cambierebbe mai e l'utente resterebbe sulla build vecchia. Da Flutter 3.22 il service
worker è uno stub che si autodisinstalla, quindi non c'è più quella rete di sicurezza.
`no-cache` non significa "non scaricare": il browser rivalida e di norma riceve `304`.

## Web app installabile

Non c'è nulla da configurare perché Chrome offra "Installa": lo fa già. Il service worker
generato da Flutter è uno stub deprecato che si autodisinstalla e va **lasciato com'è**. Un
worker proprio è stato provato e poi annullato: partiva dalla diagnosi sbagliata che Chrome
pretendesse un gestore `fetch`, mentre sul sito le due voci comparivano già. Se un domani
"Installa" non comparisse più, la diagnosi da rifare è quella, non questa.

Nel menu di Chrome le due voci fanno cose diverse:

- **Installa** → WebAPK: appare fra le app, apre **senza barra degli indirizzi**, si aggiorna
  da sola a ogni deploy (icona e nome compresi).
- **Crea scorciatoia** → segnalibro: apre con la barra; icona e nome restano quelli del momento
  in cui è stata creata. Per cambiarli va cancellata e rifatta.

### iPhone (a tutto schermo)

Aprire l'URL in Safari **non** può andare a tutto schermo: iOS non permette a una pagina di
nascondere la barra. Il tutto schermo si ottiene solo con **Condividi → Aggiungi a Home**.

Perché funzioni:

- `web/index.html`: `apple-mobile-web-app-capable` + `mobile-web-app-capable`,
  `apple-mobile-web-app-status-bar-style: default`, `viewport-fit=cover` (serve a Flutter per
  ricevere le zone sicure del notch come padding di `MediaQuery`), `user-scalable=no`.
- `web/manifest.json`: `display: standalone`, `name`/`short_name` AQUAVIS, sfondo `#F4FBF9`,
  `theme_color` `#006A65`, icone 192/512 e maskable.
- **Mai** `apple-mobile-web-app-status-bar-style: black-translucent`: il contenuto finirebbe
  sotto la barra, ma il testo resterebbe bianco e invisibile sull'AppBar chiara.
- `manifest.json` e `favicon.png` sono `no-cache`: senza, dopo un deploy nome e copie restano
  quelli vecchi. iOS li prende dalla cache al momento dell'aggiunta a Home, quindi dopo un
  rebrand va **rimossa e riaggiunta**. La WebAPK di Chrome invece si aggiorna da sola.
- I colori in `index.html`, `manifest.json` e `firebase.json` devono restare coerenti con il
  tema in `lib/main.dart` (vedi [`DESIGN_SYSTEM.md`](DESIGN_SYSTEM.md)).

## Note

- Lo smoke test `integration_test/app_smoke_test.dart` non gira sul web.
- Il `build/` non si committa; il deploy usa `build/web`.
