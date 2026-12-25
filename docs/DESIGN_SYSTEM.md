# AQUAVIS — Design system

Colori, marchio, tipografia, componenti e regole di interfaccia. Le regole tecniche di layout e
di piattaforma stanno anche in [`ARCHITECTURE.md`](ARCHITECTURE.md) e [`DEPLOY.md`](DEPLOY.md);
qui c'è ciò che riguarda l'aspetto e il comportamento visivo.

## Marchio

- Nome visibile: **AQUAVIS**. Il pacchetto resta `informatoreMS20` (vedi `CLAUDE.md`).
- `assets/logo/aquavis.svg` — logo completo: riga "AQUAVIS", gocce e sottotitolo
  "DERMOIDRACEUTICA". È mostrato in Home e nella login tramite `MarchioCompleto`
  (`home_screen.dart`). La **AppBar della Home non ha titolo**: ripetere il marchio sarebbe
  ridondante. Al suo centro, solo dal **21 dicembre al 6 gennaio**, compare l'addobbo
  natalizio (vedi sotto).
- `assets/logo/aquavis_titolo.svg` — solo la riga "AQUAVIS" (lettere + gocce), usata nel drawer.
- `assets/logo/aquavis_gocce.svg` — solo le gocce, per il cerchio del drawer.
- `assets/natale/palline_agrifoglio.svg` — addobbo natalizio: due palline (rossa e oro) con le
  foglie d'agrifoglio e le bacche. Mostrato al centro della AppBar della Home da
  `IconaNatalizia` (`widgets/icona_natale.dart`); fuori dal periodo il widget è vuoto. I colori
  festivi sono fissi (`#C4453C` rosso, `#D9A23A` oro, `#2F7D52`/`#3A8E5F` verde) e non
  derivano dal seme del tema: è una decorazione stagionale, non un colore di interfaccia.
- I colori si applicano con `colorFilter` di `flutter_svg` (`BlendMode.srcIn`).

### Icona dell'app

- Sorgente: `assets/icon/app_icon_1024.png` (gocce bianche su blu `#4FAED1`), renderizzata dal
  vettoriale. Da qui si rigenerano `web/icons/*`, `web/favicon.png`,
  `android/.../mipmap-*/ic_launcher*.png`, `ios/.../AppIcon.appiconset`,
  `macos/.../AppIcon.appiconset`, `windows/runner/resources/app_icon.ico`.
- Il PNG originale era 43×42: troppo piccolo; il tratto è stato ispessito perché a 48 px
  spariva.
- Android usa un'**icona adattiva** (`mipmap-anydpi-v26/ic_launcher.xml`): sfondo blu da
  `values/colors.xml`, gocce bianche in `ic_launcher_foreground.png` al 55% del canvas (dentro
  la safe zone di qualunque maschera). La label è `@string/app_name`.

## Colori

Il tema è Material 3 (`useMaterial3: true`) generato da un solo seme:

| Ruolo | Valore | Dove |
|---|---|---|
| **Seed** del tema | `#4ECDC4` | `lib/main.dart` → `ColorScheme.fromSeed` |
| **Primario scuro** (usato sul web) | `#006A65` | `theme-color` in `web/index.html`, `web/manifest.json` |
| **Sfondo web** | `#F4FBF9` | `web/index.html`, `background_color` del manifest |
| Blu del marchio (gocce) | `#4FAED1` | icona sorgente |
| Colore zona di default | `#4ECDC4` | `zone.coloreHex` (valore di default in `DATABASE.md`) |

**Regola**: `#4ECDC4` è il *seme* da cui Material 3 genera la palette; `#006A65` è il primario
scuro usato sul web per `theme-color`/manifest. Non sono lo stesso valore e non vanno resi
uguali. Se cambia il seed, si verifica e si aggiorna il primario usato sul web; se cambia lo
sfondo, si aggiorna `#F4FBF9` in entrambi i file. I valori in `web/index.html` sono commentati per
ricordarlo.

Colori di stato usati in liste e totali (Storico, Gestisci): spunta **verde** = fatto, X
**rossa** = annullato, stretta di mano **turchese** = concordato/confermato. La stessa icona e
lo stesso colore compaiono nella voce di totale, che fa da legenda.

## Tipografia

- Testo: `textTheme` di Material 3, nessun font custom.
- **Intestazioni di schermata**: `TitoloPagina('<sezione>')`
  (`presentation/widgets/app_bar_titolo.dart`) scrive `AQUAVIS - <sezione>` a **17 px** dentro
  un `FittedBox(scaleDown)`. Il `FittedBox` serve: "Specializzazioni" o "Periodi non
  lavorativi" con due-tre icone di azione non entrano a 360 px a 17 px. **Non** tornare al
  `titleLarge` di default (22 px): su telefono le intestazioni non ci stanno.
- Lo stamp di versione `2.0.mmgghhmm` è piccolo, sotto il marchio nel drawer (regola di
  aggiornamento in `CLAUDE.md`).

## Layout

- **Web**: l'app è centrata in una colonna con `maxWidth: 960` (`main.dart`, `builder` di
  `MaterialApp`), su fondo `surfaceContainerHighest`. È un massimo, non una larghezza fissa:
  su finestre più strette e su telefono il vincolo è inerte.
- **Telefono**: 360 px è la larghezza di riferimento dei test di layout. Le righe compatte
  (es. card di Pianifica/Gestisci) devono restare sotto i 96 px anche con i pulsanti di azione.
- **Verticale compatto**: nei form lunghi e nei loro dialoghi (es. scheda medico e schede delle
  fasce) in **verticale** la spaziatura tra i campi si riduce di 4 px (minimo 6 px) tramite
  `_spazioVerticale` in `medico_edit_screen.dart`; in orizzontale resta quella normale. Così una
  finestra bassa non richiede di scorrere per un solo campo.
- La settimana va **da lunedì a domenica**; la riga dei nomi usa `L M M G V S D`.
- Nel riepilogo settimanale i blocchi sono **5+5+5+4+1**, allineati alle righe del calendario
  (la prima settimana parte dal lunedì precedente al primo del mese).

## Locale e date

- `MaterialApp` è in italiano (`flutter_localizations`, `Locale('it','IT')`): date picker, time
  picker, "Annulla", mesi e giorni del `TableCalendar`.
- `TableCalendar` riceve `startingDayOfWeek: StartingDayOfWeek.monday`.
- La riga dei giorni (`dowTextFormatter`) e il titolo del mese (`titleTextFormatter`,
  "dicembre 2026") sono scritti in app, **non** con `intl`: `TableCalendar` chiama `DateFormat`
  con la propria locale e senza dati caricati lancia `LocaleDataException`; `locale: 'it_IT'`
  da solo non traduce e in test fa saltare il calendario.
- Formato date: `gg/mm/aaaa`; data mancante: `__/__/____`. Prezzi: `formattaEuro` /
  `PrezzoProdotto`, con listino barrato solo se diverso (`Prodotto.haSconto`, confronto con
  tolleranza sui centesimi).

## Componenti

| Componente | File | Regola |
|---|---|---|
| `TitoloPagina` | `widgets/app_bar_titolo.dart` | 17 px + `FittedBox`, come sopra |
| `MarchioCompleto` | `screens/home_screen.dart` | marchio completo in Home/login |
| `IconaNatalizia` | `widgets/icona_natale.dart` | palline e agrifoglio al centro della AppBar della Home, solo dal 21/12 al 6/01 (`inPeriodoNatalizio` in `core/date/periodo_natalizio.dart`); fuori periodo non occupa spazio |
| `TripleFilterRow` | `widgets/triple_filter_row.dart` | ASL/Distretto/Zona/Area/Stato su una riga; `provider:` sceglie il gruppo di filtri, `mostraFiltroAsl` accende la ASL dove serve |
| `CompactDateRangeField` | widget dei filtri | intervallo date compatto, `trailing` di `TripleFilterRow` |
| `AppuntamentoRigaCompatta` | `widgets/...` | riga di Pianifica/Gestisci/Calendario; `onDismiss` è `Future<bool> Function()` e la card sparisce solo se il chiamante conferma; `azioneFiltro` dentro un `Align(heightFactor: 1)` |
| `PrezzoProdotto` | `widgets/prodotto_prezzo.dart` | prezzo + listino barrato |
| `ProdottoFoto` | widget del catalogo | su web `webHtmlElementStrategy: WebHtmlElementStrategy.prefer` (CORS) |
| `FotoProdottoFullscreen` | `widgets/prodotto_foto_fullscreen.dart` | nero, `InteractiveViewer` 1×–5× |
| Grafici Report | `widgets/report_charts.dart` | barre con righe/colonne, ciambella con `CustomPainter`. **Non** aggiungere `fl_chart` per due grafici |

Dialoghi: ogni eliminazione chiede conferma; i dettagli degli appuntamenti `fatto` si aprono in
sola lettura ("Indietro" e basta). I dialoghi dei filtri leggono le anagrafiche con `watch`
mentre sono aperti: al tocco possono essere ancora in caricamento, e un nome risolto una volta
resterebbe "Non disponibile". Il popup "Filtra solo quelli :" porta il pulsante **Storico**
(icona `history`) accanto a "Spunta tutto"; la riga di Pianifica resta con la sola icona del
filtro, senza azioni aggiunte.

## Web e PWA

Colori, meta tag, `manifest.json` e regole di cache stanno in [`DEPLOY.md`](DEPLOY.md). In
sintesi visiva: nome e icona sono AQUAVIS, `display: standalone`, sfondo `#F4FBF9`, primario
`#006A65`, `apple-mobile-web-app-status-bar-style: default` (mai `black-translucent`: il testo
della barra resterebbe bianco su AppBar chiara).
