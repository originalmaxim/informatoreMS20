# AQUAVIS — Test

Cosa protegge ogni test, così chi tocca un'area sa quale regressione sta per rompere e quale
test lanciare. Le regole che i test difendono stanno in [`ARCHITECTURE.md`](ARCHITECTURE.md) e
[`PRODUCT.md`](PRODUCT.md).

## Comandi

```bash
# lint
flutter analyze

# suite (--no-pub evita il `pub get` a ogni invocation: il tempo grosso
# è la compilazione di ogni file di test, non i test)
flutter test --no-pub

# un file / un test
flutter test --no-pub test/presentation/storico_full_screen_test.dart
flutter test --no-pub --name "nome del test"

# smoke end-to-end contro il backend reale (login anonimo, Home, Pianifica;
# non scrive dati). Solo desktop/mobile: integration_test non supporta il web.
flutter test integration_test/app_smoke_test.dart -d windows --dart-define-from-file=env.json
```

## Test per area

| File | Cosa protegge |
|---|---|
| `test/data/paged_fetch_test.dart` | letture paginate con verifica dei conteggi |
| `test/data/apply_mutations_test.dart` | vista = istantanea + coda applicata sopra |
| `test/data/catalogo_fuori_dal_layer_test.dart` | il catalogo non sta in `tableSpecs`: un cambio di `datiVersion` non lo rilegge, l'invalidazione esplicita ("Ricarica") sì |
| `test/data/sqlite_store_test.dart` | cache e coda su disco |
| `test/data/mutation_sync_test.dart` | flush FIFO, anche rientrante |
| `test/data/calendario_delete_test.dart` | cancellare un id non in tabella (un proposto) non accoda nulla |
| `test/core/password_giornaliera_test.dart` | la password del giorno è `ven@dic@2026!` per il 4/12/2026 e i casi da respingere |
| `test/core/periodo_natalizio_test.dart` | il periodo natalizio va dal 21/12 al 6/01, estremi inclusi, anche attraverso il cambio d'anno |
| `test/core/medico_email_json_test.dart` | nel JSON del medico la chiave è `email` |
| `test/domain/scheduler_periodi_non_lavorativi_test.dart` | nei giorni di stop lo scheduler non propone nulla e non sposta la periodicità |
| `test/domain/scheduler_fascia_test.dart` | fascia scelta per ogni slot |
| `test/presentation/login_screen_test.dart` | senza la password di oggi non parte nessuna chiamata al backend |
| `test/presentation/filtri_pianifica_generazione_test.dart` | i filtri di Pianifica (ASL inclusa) limitano medici e **singola fascia** passati allo scheduler; i concordati restano visibili |
| `test/presentation/filtri_pianifica_gruppo_test.dart` | i filtri di Pianifica non toccano Gestisci |
| `test/presentation/appuntamenti_concordati_filtri_test.dart` | Gestisci usa i provider condivisi e applica ASL/Distretto/Zone/Aree/Stato |
| `test/presentation/appuntamenti_concordati_card_test.dart` | la card di Gestisci resta compatta e senza overflow; riga `indirizzo - zona` |
| `test/presentation/triple_filter_row_test.dart` | il dialog dei filtri non resta in caricamento se i dati arrivano dopo il tap |
| `test/presentation/pianifica_filtro_da_medico_test.dart` | il filtro da una riga: spunte iniziali, "Filtra", "Spunta tutto", "Togli filtri", "Indietro"; il pulsante Storico accanto a "Spunta tutto" apre lo storico e il popup resta sotto |
| `test/presentation/esporta_pianifica_guard_test.dart` | un secondo tocco non fa partire una seconda esportazione; a fine esportazione il pulsante torna attivo |
| `test/presentation/riga_appuntamento_filtro_layout_test.dart` | la card resta sotto 96 px anche col pulsante filtro, a 360 px |
| `test/presentation/fascia_dropdown_layout_test.dart` | il menu della fascia a due righe non trabocca |
| `test/presentation/prossimi_appuntamenti_gruppi_test.dart` | i "Saltati" sotto una sola intestazione; futuri raggruppati per giorno |
| `test/presentation/calendario_giorno_lista_test.dart` | toccare un giorno non apre un dialog; lista compatta con `indirizzo - zona`; "+" sul giorno selezionato |
| `test/presentation/calendario_nuovo_appuntamento_test.dart` | il nuovo appuntamento chiede solo medico e fascia, poi data e ora nel dettaglio; la data proposta resta modificabile |
| `test/presentation/ripartizione_settimanale_test.dart` | il riepilogo 5+5+5+4+1: settimane da lunedì, confini del mese, i proposti non contano |
| `test/presentation/gestisci_modifica_test.dart` | toccare un appuntamento apre il dettaglio; "Conferma" salva senza cambiare stato |
| `test/presentation/gestisci_nuovo_appuntamento_fascia_test.dart` | scelto il medico, la tendina fascia compare senza toccare la data |
| `test/presentation/distretti_dialog_test.dart` | in modifica ci sono Nome e Descrizione, precompilati |
| `test/presentation/home_sincronizza_test.dart` | "Sincronizza" legge tutte le tabelle, distingue cache offline ed errore non di rete |
| `test/presentation/icona_natale_test.dart` | l'addobbo natalizio è al centro della AppBar solo dal 21/12 al 6/01; fuori periodo è assente e non occupa spazio |
| `test/presentation/invalidate_tables_test.dart` | `invalidateTables` non solleva e si può richiamare più volte, anche su tabelle sconosciute |
| `test/presentation/preferenze_utente_test.dart` | le preferenze sopravvivono al riavvio, hanno un default e sono separate per utente |
| `test/presentation/appuntamento_dettaglio_test.dart` | dettaglio completo; archivia/sposta; prefissare; il vecchio cambia stato solo dopo conferma; `fatto` in sola lettura; annotazioni distinte dal medico |
| `test/presentation/appuntamento_riga_dismiss_test.dart` | lo swipe anima via la card solo se la conferma è positiva |
| `test/presentation/storico_full_screen_test.dart` | solo conclusi nel range di default 30 giorni; una riga per appuntamento; totali coerenti; concordati/confermati spenti di default; ricerca; dettaglio in sola lettura |
| `test/presentation/storico_medico_screen_test.dart` | storico del medico: intestazione con telefono/email/prodotti/annotazioni; tutte le righe salvate (future comprese, nessun proposto) dal più recente; data/ora/indirizzo/zona/annotazioni; popup con tutte le fasce |
| `test/presentation/report_screen_test.dart` | solo visite `fatto` negli ultimi 12 mesi; riepilogo compatto con totale e medie mensile/settimanale che escludono agosto e i periodi di stop; 12 colonne; torta con quote e legenda dal più visitato; top 10 con percentuale; 4 anni anche a zero; nessun overflow a 360 px |
| `test/presentation/ordinamento_alfabetico_test.dart` | distretti, zone e aree in ordine alfabetico; prossimo codice area = massimo numerico |
| `test/presentation/medici_list_riga_test.dart` | riga `Distr./Zona` senza specializzazione in chiaro; date fisse `Ultima Visita : … Prossima : …`; prossima solo concordati/confermati futuri; ultima = ultimo `fatto` non futuro |
| `test/presentation/medici_filtro_asl_test.dart` | l'elenco Medici mostra il filtro ASL e filtra sulla fascia principale (ASL del distretto) |
| `test/presentation/medico_edit_fasce_refetch_test.dart` | la scheda segue il refetch delle fasce; una modifica salvata si vede subito; una non salvata non viene sovrascritta |
| `test/presentation/medico_edit_elimina_e_uscita_test.dart` | cestino in AppBar con conferma; icona storico in AppBar che apre la stessa schermata di Pianifica; uscita con modifiche chiede conferma, senza modifiche no |
| `test/presentation/medico_fascia_modifica_test.dart` | riepilogo delle fasce con orario e giorni sulla stessa riga e `indirizzo • zona` senza etichette su una riga sola, distretto assente; la scheda "Fascia" si apre diretta, con lo switch "Disattivata" accanto al titolo, area e durata sulla stessa riga e l'intervallo dentro (Inizio/Fine); cambiare l'orario nella scheda aggiorna il riepilogo |
| `test/presentation/medico_disattivato_test.dart` | un medico disattivato non è proposto né selezionabile per nuovi appuntamenti, ma i suoi appuntamenti restano; un medico con sole fasce disattive non è proposto ma resta selezionabile |
| `test/presentation/medico_email_test.dart` | `email` compare solo nella scheda del medico, parte dal valore salvato, viene scritta dal "Salva" e `copyWith(email: null)` la svuota |
| `test/presentation/medico_riga_switch_layout_test.dart` | specializzazione, periodo giorni e switch "Disattivo" sulla stessa riga, senza overflow a 360 px |
| `test/presentation/periodi_non_lavorativi_test.dart` | elenco e editor dei periodi |
| `test/presentation/prodotti_screen_test.dart` | catalogo per categoria; listino barrato solo se diverso; varianti; spunta senza overflow a 360 px; dettaglio con foto a schermo intero e zoom; link che apre il launcher; scheda attiva per tutti; dialogo email con medico/email, inserimento manuale e «Manca configurazione posta.» |

## Regola

Una modifica che rompe un comportamento protetto **non** si "sistema" cambiando il test: il test
è la specifica. Se il comportamento deve cambiare davvero, si aggiorna il test e la
documentazione nello stesso commit, spiegando il perché nella descrizione del commit.
