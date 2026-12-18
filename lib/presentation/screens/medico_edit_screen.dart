import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/specializzazione_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/screens/specializzazioni_screen.dart';
import 'package:informatoreMS20/presentation/screens/storico_medico_screen.dart';
import 'package:uuid/uuid.dart';

class MedicoEditScreen extends ConsumerStatefulWidget {
  final Medico? medico;

  const MedicoEditScreen({super.key, this.medico});

  @override
  ConsumerState<MedicoEditScreen> createState() => _MedicoEditScreenState();
}

class _MedicoEditScreenState extends ConsumerState<MedicoEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nomeCtrl;
  late final TextEditingController _periodicitaCtrl;
  late final TextEditingController _annotazioniCtrl;
  late final TextEditingController _telefonoCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _prodottiCtrl;
  late String? _selectedSpecializzazioneId;
  late List<FasciaOraria> _fasce;

  /// Ultima lista ricevuta dal provider e già applicata a [_fasce].
  ///
  /// Serve a riconoscere un **nuovo** dato (rifetch dopo un salvataggio, o
  /// realtime da un altro dispositivo) senza rieseguire `setState` a ogni
  /// build: il provider restituisce una lista nuova a ogni lettura, quindi
  /// l'identità dell'istanza distingue i due casi.
  List<FasciaOraria>? _fasceDalProvider;

  /// true quando l'utente ha modificato le fasce in questa schermata e non ha
  /// ancora salvato: da quel momento un refetch non deve sovrascrivere.
  bool _modificheLocali = false;

  /// Anagrafica al momento dell'apertura, per capire se l'utente ha toccato
  /// qualcosa. Le fasce hanno il loro flag ([_modificheLocali]); questi campi
  /// sono tutti quelli del form che il "Salva" finale scrive.
  late final Map<String, Object?> _anagraficaIniziale;

  /// true quando il salvataggio è andato a buon fine: da lì l'uscita è libera
  /// e non si chiede conferma.
  bool _salvato = false;

  /// Id delle fasce già in tabella che l'utente ha tolto dalla lista: la
  /// DELETE parte al "Salva" finale, insieme al resto. Una fascia nuova
  /// (id effimero, mai scritta) non entra qui: togliendola non c'è nulla da
  /// cancellare.
  final Set<String> _fasceDaEliminare = {};

  /// Stato dello switch "Medico disattivato". Letto una volta in `initState`
  /// e poi pilotato dal form: fa parte dell'anagrafica salvata con `_salva`.
  late bool _disattivato;

  @override
  void initState() {
    super.initState();
    final m = widget.medico;
    _nomeCtrl = TextEditingController(text: m?.nome ?? '');
    _periodicitaCtrl = TextEditingController(text: m?.periodicitaGiorni.toString() ?? '30');
    _annotazioniCtrl = TextEditingController(text: m?.annotazioni ?? '');
    _telefonoCtrl = TextEditingController(text: m?.telefono ?? '');
    _emailCtrl = TextEditingController(text: m?.email ?? '');
    _prodottiCtrl = TextEditingController(text: m?.prodotti ?? '');
    _selectedSpecializzazioneId = m?.specializzazioneId;
    _disattivato = m?.disattivato ?? false;
    _fasce = []; // Verranno caricate nel build
    _anagraficaIniziale = _istantaneaAnagrafica();

    // Ogni modifica a un campo di testo conta come "da salvare": così uscendo
    // senza premere "Salva" si chiede conferma anche per l'anagrafica, non
    // solo per le fasce.
    for (final ctrl in [
      _nomeCtrl,
      _periodicitaCtrl,
      _annotazioniCtrl,
      _telefonoCtrl,
      _emailCtrl,
      _prodottiCtrl,
    ]) {
      ctrl.addListener(_suModificaAnagrafica);
    }
  }

  /// Stato attuale dei campi del form che `_salva` scrive.
  Map<String, Object?> _istantaneaAnagrafica() => {
        'nome': _nomeCtrl.text,
        'periodicita': _periodicitaCtrl.text,
        'annotazioni': _annotazioniCtrl.text,
        'telefono': _telefonoCtrl.text,
        'email': _emailCtrl.text,
        'prodotti': _prodottiCtrl.text,
        'specializzazione': _selectedSpecializzazioneId,
        'disattivato': _disattivato,
      };

  /// true se l'utente ha modificato qualcosa che il "Salva" finale deve
  /// ancora scrivere (fasce oppure anagrafica).
  bool _haModificheNonSalvate() {
    if (_salvato) return false;
    if (_modificheLocali) return true;
    final attuale = _istantaneaAnagrafica();
    return _anagraficaIniziale.entries.any(
      (e) => attuale[e.key] != e.value,
    );
  }

  void _suModificaAnagrafica() {
    // Solo per ridisegnare: `PopScope` rilegge `_haModificheNonSalvate()` a
    // ogni build, e il flag non è uno stato a sé.
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final ctrl in [
      _nomeCtrl,
      _periodicitaCtrl,
      _annotazioniCtrl,
      _telefonoCtrl,
      _emailCtrl,
      _prodottiCtrl,
    ]) {
      ctrl.removeListener(_suModificaAnagrafica);
    }
    _nomeCtrl.dispose();
    _periodicitaCtrl.dispose();
    _annotazioniCtrl.dispose();
    _telefonoCtrl.dispose();
    _emailCtrl.dispose();
    _prodottiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final specializzazioniAsync = ref.watch(specializzazioneProvider);
    // In verticale (telefono) i campi sono più ravvicinati: si recupera spazio
    // per far stare più contenuto nella stessa schermata.
    final compatto = MediaQuery.orientationOf(context) == Orientation.portrait;

    // Carica le fasce orarie del medico se in modifica
    final medicoId = widget.medico?.id ?? '';
    final fasceAsync = medicoId.isNotEmpty
        ? ref.watch(fasceOrarieMedicoProvider(medicoId))
        : const AsyncData(<FasciaOraria>[]);

    // Aggiorna _fasce quando il provider consegna dati **nuovi**.
    //
    // Prima la lista veniva seminata una volta sola, quando `_fasce` era
    // vuota. Dopo un salvataggio il provider viene invalidato ma continua a
    // esporre il valore precedente (`AsyncLoading` con `hasValue == true`)
    // finché la rilettura non finisce: riaprendo la scheda in quella finestra
    // la schermata copiava il valore vecchio e, una volta arrivato quello
    // nuovo, non lo applicava più. La modifica sembrava sparita e ricompariva
    // solo salvando una seconda volta.
    //
    // Ora si applica ogni consegna conclusa (anche se `_fasce` è già piena),
    // saltando solo i dati già applicati (`_fasceDalProvider`): durante la
    // rilettura il provider espone ancora l'istantanea precedente, che si
    // mostra per non svuotare la lista, e appena arriva il nuovo dato la
    // schermata lo applica. Se l'utente ha modifiche non salvate, la consegna
    // del server NON le sovrascrive: le sue modifiche vincono.
    if (fasceAsync.hasValue && !identical(fasceAsync.value, _fasceDalProvider)) {
      final nuove = fasceAsync.value!;
      _fasceDalProvider = nuove;
      if (!_modificheLocali) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_modificheLocali) {
            setState(() {
              _fasce = List<FasciaOraria>.from(nuove);
            });
          }
        });
      }
    }

    // Debug: log errori
    if (fasceAsync.hasError) {
      print('ERRORE fasceOrarieMedicoProvider: ${fasceAsync.error}');
    }

    return PopScope(
      // Uscendo con modifiche non salvate (fasce aggiunte/modificate/eliminate
      // o anagrafica toccata) si chiede conferma: il "Salva" finale è l'unico
      // punto che scrive, quindi tornare indietro senza di lui perde tutto in
      // silenzio.
      canPop: !_haModificheNonSalvate(),
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _confermaUscita();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.medico == null ? 'Nuovo Medico' : 'Modifica Medico'),
          centerTitle: true,
          actions: [
            if (widget.medico != null) ...[
              // Stessa schermata di Pianifica: storico di tutte le visite
              // salvate, con intestazione anagrafica e popup delle fasce.
              // Non è un salvataggio né una modifica: le modifiche locali
              // restano nella scheda e si ritrovano tornando indietro.
              IconButton(
                icon: const Icon(Icons.history_rounded),
                tooltip: 'Storico visite',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        StoricoMedicoScreen(medicoId: widget.medico!.id),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline),
                color: Colors.red,
                tooltip: 'Elimina medico',
                onPressed: _elimina,
              ),
            ],
          ],
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: EdgeInsets.all(compatto ? 12 : 16),
            children: [
              TextFormField(
                controller: _nomeCtrl,
                decoration: const InputDecoration(labelText: 'Nome'),
                validator: (v) => v?.isEmpty ?? true ? 'Campo obbligatorio' : null,
              ),
              SizedBox(height: _spazioVerticale(context, 16)),
              // Specializzazione, periodo e switch sulla stessa riga: tre
              // controlli brevi, tre righe intere sarebbero spazio sprecato in
              // verticale.
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: 3,
                    child: specializzazioniAsync.when(
                      data: (specializzazioni) {
                        // Verifica che il valore selezionato esista nella lista
                        final validValue = _selectedSpecializzazioneId != null &&
                            specializzazioni.any(
                              (s) => s.id == _selectedSpecializzazioneId,
                            )
                            ? _selectedSpecializzazioneId
                            : null;

                        if (specializzazioni.isEmpty) {
                          return Tooltip(
                            message: 'Aggiungi specializzazioni',
                            child: OutlinedButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        const SpecializzazioniScreen(),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.add, size: 16),
                              label: const Text(
                                'Aggiungi',
                                style: TextStyle(fontSize: 12),
                              ),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                            ),
                          );
                        }

                        return DropdownButtonFormField<String>(
                          value: validValue,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Specializzazione',
                            isDense: true,
                          ),
                          items: specializzazioni.map((s) => DropdownMenuItem(
                                value: s.id,
                                child: Row(
                                  children: [
                                    Icon(
                                      s.icona,
                                      size: 16,
                                      color: Theme.of(context).colorScheme.primary,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        s.nome,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              )).toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setState(() {
                                _selectedSpecializzazioneId = v;
                              });
                            }
                          },
                          validator: (v) =>
                              v == null ? 'Seleziona una specializzazione' : null,
                        );
                      },
                      loading: () => const LinearProgressIndicator(),
                      error: (_, __) => const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _periodicitaCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Periodo giorni',
                        isDense: true,
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 4),
                  // Disattivo: l'intero blocco è toccabile, così l'etichetta
                  // funziona da secondo bersaglio per lo switch.
                  Tooltip(
                    message: _disattivato ? 'Medico disattivato' : 'Medico attivo',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setState(() => _disattivato = !_disattivato),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Switch(
                            value: _disattivato,
                            onChanged: (v) =>
                                setState(() => _disattivato = v),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                          const Text(
                            'Disattivo',
                            style: TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: _spazioVerticale(context, 16)),
              TextFormField(
                controller: _annotazioniCtrl,
                decoration: const InputDecoration(labelText: 'Annotazioni'),
              ),
              SizedBox(height: _spazioVerticale(context, 8)),
              TextFormField(
                controller: _telefonoCtrl,
                decoration: const InputDecoration(
                  labelText: 'Telefono',
                  hintText: 'Più numeri con annotazioni libere',
                  prefixIcon: Icon(Icons.phone_rounded),
                ),
                keyboardType: TextInputType.multiline,
                maxLines: null,
                minLines: 1,
              ),
              SizedBox(height: _spazioVerticale(context, 8)),
              TextFormField(
                controller: _emailCtrl,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  hintText: 'nome@esempio.it',
                  prefixIcon: Icon(Icons.alternate_email_rounded),
                ),
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
              ),
              SizedBox(height: _spazioVerticale(context, 8)),
              TextFormField(
                controller: _prodottiCtrl,
                decoration: const InputDecoration(labelText: 'Prodotti'),
              ),
              SizedBox(height: _spazioVerticale(context, 16)),
              _buildFasceSection(),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _salva,
                child: Text(widget.medico == null ? 'Aggiungi Medico' : 'Salva Modifiche'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Switch "Disattivo", sulla stessa riga di Specializzazione e Periodo
  /// giorni (vedi `build`).
  ///
  /// Distinto dallo switch "Disattivata" delle singole fasce (isFittizia):
  /// quello rende una fascia non proponibile in Pianifica ma la lascia usare
  /// per un appuntamento manuale; questo toglie il medico dalla
  /// pianificazione e dalle selezioni di un nuovo appuntamento. Gli
  /// appuntamenti già esistenti restano visibili.

  Widget _buildFasceSection() {
    // In verticale (telefono) le card sono più ravvicinate: si recupera spazio
    // senza togliere contenuto.
    final compatto =
        MediaQuery.orientationOf(context) == Orientation.portrait;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Fasce Orarie',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Le fasce orarie sono obbligatorie e contengono tutti i dettagli (distretto, zona, struttura, indirizzo, durata).',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.grey.shade600,
                fontStyle: FontStyle.italic,
              ),
        ),
        SizedBox(height: compatto ? 6 : 8),
        if (_fasce.isEmpty)
          Text(
            'Nessuna fascia oraria aggiunta',
            style: TextStyle(color: Colors.grey.shade600, fontStyle: FontStyle.italic),
          ),
        ..._fasce.asMap().entries.map((entry) {
          final index = entry.key;
          final fascia = entry.value;

          // Riepilogo: orario e giorni sulla prima riga, indirizzo e zona
          // sulla seconda (una riga sola, troncata se serve), senza etichette:
          // i due valori si distinguono da soli e la riga resta più corta.
          // Il distretto non compare qui: si sceglie nella scheda di modifica.
          String? zonaLabel;
          final zoneAsync = ref.watch(zoneProvider);
          if (zoneAsync.hasValue) {
            try {
              final z = zoneAsync.valueOrNull!
                  .firstWhere((z) => z.id == fascia.zonaId);
              zonaLabel = z.nome;
            } catch (_) {
              zonaLabel = null;
            }
          }

          final indirizzo = fascia.indirizzo?.trim();
          final rigaIndirizzoZona = [
            if (indirizzo != null && indirizzo.isNotEmpty) indirizzo,
            if (zonaLabel != null && zonaLabel.isNotEmpty) zonaLabel,
          ].join(' • ');

          final giorniLabel = fascia.tuttiIGiorni
              ? 'Tutti i giorni'
              : fascia.giorniSettimana!.map((g) => g.label).join(', ');

          // Colore sfondo diverso per fasce disattivate (isFittizia)
          final cardColor = fascia.isFittizia
              ? Colors.grey.shade300
              : Theme.of(context).colorScheme.surface;

          return Card(
            margin: EdgeInsets.only(bottom: compatto ? 6 : 8),
            color: cardColor,
            child: ExpansionTile(
              // Orario e giorni sulla stessa riga: il numero della fascia
              // accanto all'orario (principale / nr) è stato tolto, così la
              // riga dei giorni non occupa più un'altezza sua. Resta nella
              // scheda di modifica della fascia.
              title: Row(
                children: [
                  if (fascia.isFittizia) ...[
                    Icon(Icons.visibility_off_rounded, size: 16, color: Colors.grey.shade600),
                    const SizedBox(width: 4),
                  ],
                  Text('${fascia.inizio.formatTime()} - ${fascia.fine.formatTime()}'),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      giorniLabel,
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              subtitle: rigaIndirizzoZona.isNotEmpty
                  ? Text(
                      rigaIndirizzoZona,
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  : null,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit, color: Colors.blue),
                    onPressed: () => _modificaFascia(index),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red),
                    tooltip: 'Elimina fascia',
                    onPressed: () async {
                      // Conferma SEMPRE: il tasto è accanto a "Modifica" e una
                      // fascia cancellata per sbaglio non si recupera.
                      final conferma = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Elimina fascia oraria'),
                          content: Text(
                            'Vuoi eliminare la fascia '
                            '${fascia.inizio.formatTime()} – ${fascia.fine.formatTime()}?\n\n'
                            'La cancellazione viene scritta in tabella al '
                            'salvataggio del medico.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Annulla'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.red,
                              ),
                              child: const Text('Elimina'),
                            ),
                          ],
                        ),
                      );
                      if (conferma != true || !mounted) return;

                      // La fascia esce dalla lista locale: la DELETE fisica
                      // parte al "Salva" finale, insieme al resto. Così il
                      // salvataggio resta l'unico punto che scrive, e uscire
                      // senza salvare non cancella niente (il PopScope avvisa).
                      // Se ci sono appuntamenti collegati è il database a
                      // rifiutare (foreign key); per toglierla solo dallo
                      // schedulatore si usa il flag "Disattivata" (isFittizia).
                      final fasciaId = fascia.id;
                      setState(() {
                        _fasce.removeAt(index);
                        _modificheLocali = true;
                        if (fasciaId != null) _fasceDaEliminare.add(fasciaId);
                      });
                    },
                  ),
                ],
              ),
              children: [
                if (fascia.struttura != null || fascia.indirizzo != null || fascia.tempoVisitaMinuti != null)
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: compatto ? 6 : 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (fascia.struttura != null)
                          Text('Struttura: ${fascia.struttura}', style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                        if (fascia.indirizzo != null)
                          Text('Indirizzo: ${fascia.indirizzo}', style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                        if (fascia.tempoVisitaMinuti != null)
                          Text('Durata: ${fascia.tempoVisitaMinuti} min', style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                      ],
                    ),
                  ),
              ],
            ),
          );
        }),
        TextButton.icon(
          onPressed: _aggiungiFascia,
          icon: const Icon(Icons.add),
          label: const Text('Aggiungi Fascia'),
        ),
      ],
    );
  }

  Future<void> _aggiungiFascia() async {
    // Determina se usare i valori della fascia principale (nr=0)
    // Usa try-catch per gestire il caso in cui firstWhere non trova elementi
    FasciaOraria? fasciaPrincipale;
    try {
      fasciaPrincipale = _fasce.firstWhere((f) => f.nr == 0);
    } catch (_) {
      fasciaPrincipale = null;
    }
    final usaNaDettagliPrincipale = fasciaPrincipale != null && _fasce.isNotEmpty;

    // Mostra dialog per scegliere tra "richiama" o "nuovi dettagli"
    final Map<String, dynamic>? dettagliFascia;
    if (usaNaDettagliPrincipale) {
      final scelta = await showDialog<bool>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Dettagli fascia'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Richiama dati fascia principale'),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Imposta dettagli specifici'),
            ),
          ],
        ),
      );

      if (scelta == true) {
        // Usa i valori della fascia principale
        dettagliFascia = {
          'distrettoId': fasciaPrincipale!.distrettoId,
          'zonaId': fasciaPrincipale.zonaId,
          'struttura': fasciaPrincipale.struttura,
          'indirizzo': fasciaPrincipale.indirizzo,
          'tempoVisitaMinuti': fasciaPrincipale.tempoVisitaMinuti,
          'idArea': fasciaPrincipale.idArea,
        };
      } else if (scelta == false) {
        // Mostra dialog per nuovi dettagli
        dettagliFascia = await _selezionaDettagliFasciaCompleta();
      } else {
        return; // Annullato
      }
    } else {
      // Prima fascia - richiedi sempre tutti i dettagli
      dettagliFascia = await _selezionaDettagoCompletaPrimaFascia();
    }

    if (dettagliFascia == null || !mounted) return;

    // Usa i giorni selezionati nel dialog (se presenti) o chiedi all'utente
    List<GiornoSettimana>? giorniSelezionati = dettagliFascia['giorniSettimana'] as List<GiornoSettimana>?;

    // Se non ci sono giorni nel dialog, chiedi ora
    if (dettagliFascia['giorniSettimana'] == null) {
      final sceltaGiorni = await showDialog<bool>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Selezione giorni'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Tutti i giorni della settimana'),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Giorni specifici della settimana'),
            ),
          ],
        ),
      );

      if (sceltaGiorni == false) {
        giorniSelezionati = await _selezionaGiorni();
        if (giorniSelezionati == null || giorniSelezionati.isEmpty) return;
      }
    }

    final timeInizio = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (timeInizio == null || !mounted) return;

    final timeFine = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 12, minute: 0),
    );
    if (timeFine == null || !mounted) return;

    // Calcola il nr progressivo: usa 0 se è la prima fascia, altrimenti max+1
    final nr = _fasce.isEmpty
        ? 0
        : (_fasce.map((f) => f.nr).reduce((a, b) => a > b ? a : b) + 1);

    if (mounted) {
      setState(() {
        _fasce.add(FasciaOraria(
          id: const Uuid().v4(),
          idMedico: widget.medico?.id ?? '',
          nr: nr,
          minutiInizio: timeInizio.hour * 60 + timeInizio.minute,
          minutiFine: timeFine.hour * 60 + timeFine.minute,
          giorniSettimana: giorniSelezionati,
          distrettoId: dettagliFascia!['distrettoId'] as int,
          zonaId: dettagliFascia['zonaId'] as String,
          struttura: dettagliFascia['struttura'] as String?,
          indirizzo: dettagliFascia['indirizzo'] as String?,
          tempoVisitaMinuti: dettagliFascia['tempoVisitaMinuti'] as int?,
          idArea: dettagliFascia['idArea'] as String?,
        ));
        _modificheLocali = true;
      });
    }
  }

  /// Mostra un dialog per selezionare i giorni della settimana.
  Future<List<GiornoSettimana>?> _selezionaGiorni() async {
    final result = await showDialog<List<GiornoSettimana>?>(
      context: context,
      builder: (context) {
        final tempSelezionati = <GiornoSettimana>[];
        return AlertDialog(
          title: const Text('Seleziona i giorni'),
          content: StatefulBuilder(
            builder: (context, setDialogState) {
              return Wrap(
                spacing: 8,
                children: GiornoSettimana.values.map((giorno) {
                  final isSelected = tempSelezionati.contains(giorno);
                  return FilterChip(
                    label: Text(giorno.label),
                    selected: isSelected,
                    onSelected: (selected) {
                      setDialogState(() {
                        if (selected) {
                          tempSelezionati.add(giorno);
                        } else {
                          tempSelezionati.remove(giorno);
                        }
                      });
                    },
                  );
                }).toList(),
              );
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, null),
              child: const Text('Annulla'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, tempSelezionati),
              child: const Text('Conferma'),
            ),
          ],
        );
      },
    );

    return result;
  }

  /// Mostra un dialog per selezionare tutti i dettagli della fascia oraria (per nuove fasce).
  Future<Map<String, dynamic>?> _selezionaDettagliFasciaCompleta() async {
    return showDialog<Map<String, dynamic>?>(
      context: context,
      builder: (context) {
        int? selectedDistretto;
        String? selectedZonaId;
        String? selectedIdArea;
        String? struttura;
        String? indirizzo;
        int? tempoVisitaMinuti;
        bool isDisattivata = false;

        return AlertDialog(
          title: const Text('Dettagli fascia'),
          content: SingleChildScrollView(
            child: Consumer(
              builder: (context, ref, _) {
                final distrettiAsync = ref.watch(distrettoProvider);
                final zoneAsync = ref.watch(zoneProvider);

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Distretto
                    distrettiAsync.when(
                      data: (distretti) => DropdownButtonFormField<int>(
                        value: selectedDistretto,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Distretto'),
                        items: distretti.map((d) {
                              final label = d.campoDescrittivo.length > 20
                                  ? '${d.campoDescrittivo.substring(0, 20)}...'
                                  : d.campoDescrittivo;
                              return DropdownMenuItem(
                                value: d.codice,
                                child: Text(label),
                              );
                            }).toList(),
                        onChanged: (v) => selectedDistretto = v,
                        validator: (v) => v == null ? 'Seleziona un distretto' : null,
                      ),
                      loading: () => const LinearProgressIndicator(),
                      error: (_, __) => const Text('Errore caricamento distretti'),
                    ),
                    SizedBox(height: _spazioVerticale(context, 12)),
                    // Zona
                    zoneAsync.when(
                      data: (zone) => DropdownButtonFormField<String>(
                        value: selectedZonaId,
                        decoration: const InputDecoration(labelText: 'Zona'),
                        items: zone.map((z) => DropdownMenuItem(
                              value: z.id,
                              child: Row(
                                children: [
                                  Container(
                                    width: 12,
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: z.colore,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(z.nome),
                                ],
                              ),
                            )).toList(),
                        onChanged: (v) => selectedZonaId = v,
                        validator: (v) => v == null ? 'Seleziona una zona' : null,
                      ),
                      loading: () => const LinearProgressIndicator(),
                      error: (_, __) => const Text('Errore caricamento zone'),
                    ),
                    SizedBox(height: _spazioVerticale(context, 12)),
                    TextFormField(
                      decoration: const InputDecoration(labelText: 'Struttura'),
                      onChanged: (v) => struttura = v,
                    ),
                    SizedBox(height: _spazioVerticale(context, 12)),
                    TextFormField(
                      decoration: const InputDecoration(labelText: 'Indirizzo'),
                      onChanged: (v) => indirizzo = v,
                    ),
                    SizedBox(height: _spazioVerticale(context, 12)),
                    _AreaDropdownField(
                      value: selectedIdArea,
                      onChanged: (v) => selectedIdArea = v,
                    ),
                    SizedBox(height: _spazioVerticale(context, 12)),
                    TextFormField(
                      decoration: const InputDecoration(labelText: 'Durata visita (min)'),
                      keyboardType: TextInputType.number,
                      onChanged: (v) => tempoVisitaMinuti = int.tryParse(v),
                    ),
                  ],
                );
              },
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, null), child: const Text('Annulla')),
            TextButton(
              onPressed: () {
                if (selectedDistretto != null &&
                    selectedZonaId != null &&
                    selectedIdArea != null) {
                  Navigator.pop(context, {
                    'distrettoId': selectedDistretto,
                    'zonaId': selectedZonaId,
                    'struttura': struttura,
                    'indirizzo': indirizzo,
                    'tempoVisitaMinuti': tempoVisitaMinuti,
                    'isFittizia': isDisattivata,
                    'idArea': selectedIdArea,
                  });
                }
              },
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  /// Mostra un dialog per selezionare tutti i dettagli della prima fascia.
  Future<Map<String, dynamic>?> _selezionaDettagoCompletaPrimaFascia() async {
    return showDialog<Map<String, dynamic>?>(
      context: context,
      builder: (context) {
        int? selectedDistretto;
        String? selectedZonaId;
        String? selectedIdArea;
        String? struttura;
        String? indirizzo;
        int? tempoVisitaMinuti;
        List<GiornoSettimana> giorniSelezionati = [];
        bool isDisattivata = false;

        return AlertDialog(
          title: const Text('Dettagli fascia principale'),
          content: SingleChildScrollView(
            child: Consumer(
              builder: (context, ref, _) {
                final distrettiAsync = ref.watch(distrettoProvider);
                final zoneAsync = ref.watch(zoneProvider);

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    distrettiAsync.when(
                      data: (distretti) => DropdownButtonFormField<int>(
                        value: selectedDistretto,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Distretto'),
                        items: distretti.map((d) {
                              final label = d.campoDescrittivo.length > 20
                                  ? '${d.campoDescrittivo.substring(0, 20)}...'
                                  : d.campoDescrittivo;
                              return DropdownMenuItem(
                                value: d.codice,
                                child: Text(label),
                              );
                            }).toList(),
                        onChanged: (v) => selectedDistretto = v,
                      ),
                      loading: () => const LinearProgressIndicator(),
                      error: (_, __) => const Text('Errore caricamento distretti'),
                    ),
                    SizedBox(height: _spazioVerticale(context, 12)),
                    zoneAsync.when(
                      data: (zone) => DropdownButtonFormField<String>(
                        value: selectedZonaId,
                        decoration: const InputDecoration(labelText: 'Zona'),
                        items: zone.map((z) => DropdownMenuItem(
                              value: z.id,
                              child: Row(
                                children: [
                                  Container(
                                    width: 12,
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: z.colore,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(z.nome),
                                ],
                              ),
                            )).toList(),
                        onChanged: (v) => selectedZonaId = v,
                      ),
                      loading: () => const LinearProgressIndicator(),
                      error: (_, __) => const Text('Errore caricamento zone'),
                    ),
                    SizedBox(height: _spazioVerticale(context, 12)),
                    TextFormField(
                      decoration: const InputDecoration(labelText: 'Struttura'),
                      onChanged: (v) => struttura = v,
                    ),
                    SizedBox(height: _spazioVerticale(context, 12)),
                    TextFormField(
                      decoration: const InputDecoration(labelText: 'Indirizzo'),
                      onChanged: (v) => indirizzo = v,
                    ),
                    SizedBox(height: _spazioVerticale(context, 12)),
                    _AreaDropdownField(
                      value: selectedIdArea,
                      onChanged: (v) => selectedIdArea = v,
                    ),
                    SizedBox(height: _spazioVerticale(context, 12)),
                    TextFormField(
                      decoration: const InputDecoration(
                        labelText: 'Durata visita (min)',
                        hintText: '30',
                      ),
                      keyboardType: TextInputType.number,
                      onChanged: (v) => tempoVisitaMinuti = int.tryParse(v),
                    ),
                    SizedBox(height: _spazioVerticale(context, 16)),
                    const Text('Giorni della settimana:', style: TextStyle(fontWeight: FontWeight.bold)),
                    StatefulBuilder(
                      builder: (context, setDialogState) {
                        return Wrap(
                          spacing: 8,
                          children: GiornoSettimana.values.map((giorno) {
                            final isSelected = giorniSelezionati.contains(giorno);
                            return FilterChip(
                              label: Text(giorno.label.substring(0, 2)),
                              selected: isSelected,
                              onSelected: (selected) {
                                setDialogState(() {
                                  if (selected) {
                                    giorniSelezionati.add(giorno);
                                  } else {
                                    giorniSelezionati.remove(giorno);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, null), child: const Text('Annulla')),
            TextButton(
              onPressed: () {
                if (selectedDistretto != null &&
                    selectedZonaId != null &&
                    selectedIdArea != null) {
                  Navigator.pop(context, {
                    'distrettoId': selectedDistretto,
                    'zonaId': selectedZonaId,
                    'struttura': struttura,
                    'indirizzo': indirizzo,
                    'tempoVisitaMinuti': tempoVisitaMinuti,
                    'giorniSettimana': giorniSelezionati.isEmpty ? null : giorniSelezionati,
                    'isFittizia': isDisattivata,
                    'idArea': selectedIdArea,
                  });
                }
              },
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  /// Modifica una fascia esistente.
  ///
  /// Orario e intervallo si scelgono **dentro** la scheda, prima dei giorni:
  /// la finestra non chiede più l'orologio all'apertura, così si vede subito
  /// cosa si sta modificando e si annulla in un tocco.
  Future<void> _modificaFascia(int index) async {
    final fascia = _fasce[index];

    final result = await showDialog<Map<String, dynamic>?>(
      context: context,
      builder: (context) {
        int? selectedDistretto = fascia.distrettoId;
        String? selectedZonaId = fascia.zonaId;
        String? selectedIdArea = fascia.idArea;
        String? struttura = fascia.struttura;
        String? indirizzo = fascia.indirizzo;
        int? tempoVisitaMinuti = fascia.tempoVisitaMinuti;
        TimeOfDay orarioInizio = fascia.inizio;
        TimeOfDay orarioFine = fascia.fine;

        // Giorni della settimana
        final giorniSelezionati = List<GiornoSettimana>.from(fascia.giorniSettimana ?? GiornoSettimana.values);
        bool isDisattivata = fascia.isFittizia;
        final spazio = _spazioVerticale(context);

        return AlertDialog(
          // Titolo ridotto a "Fascia": accanto c'è lo switch "Disattivata",
          // che prima occupava una riga del contenuto.
          title: Row(
            children: [
              const Text('Fascia'),
              const Spacer(),
              StatefulBuilder(
                builder: (context, setTitoloState) => Tooltip(
                  message: isDisattivata ? 'Fascia disattivata' : 'Fascia attiva',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setTitoloState(
                      () => isDisattivata = !isDisattivata,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Switch(
                          value: isDisattivata,
                          onChanged: (v) =>
                              setTitoloState(() => isDisattivata = v),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                        const Text(
                          'Disattivata',
                          style: TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Consumer(
              builder: (context, ref, _) {
                final distrettiAsync = ref.watch(distrettoProvider);
                final zoneAsync = ref.watch(zoneProvider);

                // Un solo StatefulBuilder per tutto il contenuto: switch,
                // orario e giorni sono stato locale del dialogo e devono
                // ridisegnarsi insieme, senza perdere i campi già digitati.
                return StatefulBuilder(
                  builder: (context, setDialogState) {
                    Future<void> scegliOrario({required bool inizio}) async {
                      final scelto = await showTimePicker(
                        context: context,
                        initialTime: inizio ? orarioInizio : orarioFine,
                      );
                      if (scelto == null) return;
                      setDialogState(() {
                        if (inizio) {
                          orarioInizio = scelto;
                        } else {
                          orarioFine = scelto;
                        }
                      });
                    }

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        distrettiAsync.when(
                          data: (distretti) => DropdownButtonFormField<int>(
                            value: selectedDistretto,
                            decoration: const InputDecoration(labelText: 'Distretto'),
                            isExpanded: true,
                            items: distretti.map((d) {
                                  final label = d.campoDescrittivo.length > 20
                                      ? '${d.campoDescrittivo.substring(0, 20)}...'
                                      : d.campoDescrittivo;
                                  return DropdownMenuItem(
                                    value: d.codice,
                                    child: Text(label),
                                  );
                                }).toList(),
                            onChanged: (v) => selectedDistretto = v,
                          ),
                          loading: () => const LinearProgressIndicator(),
                          error: (_, __) => const Text('Errore'),
                        ),
                        SizedBox(height: spazio),
                        zoneAsync.when(
                          data: (zone) => DropdownButtonFormField<String>(
                            value: selectedZonaId,
                            decoration: const InputDecoration(labelText: 'Zona'),
                            items: zone.map((z) => DropdownMenuItem(
                                  value: z.id,
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 12,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          color: z.colore,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(z.nome),
                                    ],
                                  ),
                                )).toList(),
                            onChanged: (v) => selectedZonaId = v,
                          ),
                          loading: () => const LinearProgressIndicator(),
                          error: (_, __) => const Text('Errore'),
                        ),
                        SizedBox(height: spazio),
                        // Area e durata sulla stessa riga: la durata stava in
                        // una riga sua e allungava la scheda.
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: _AreaDropdownField(
                                value: selectedIdArea,
                                onChanged: (v) => selectedIdArea = v,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextFormField(
                                initialValue: tempoVisitaMinuti?.toString() ?? '',
                                decoration: const InputDecoration(
                                  labelText: 'Durata (min)',
                                  isDense: true,
                                ),
                                keyboardType: TextInputType.number,
                                onChanged: (v) =>
                                    tempoVisitaMinuti = int.tryParse(v),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: spazio),
                        TextFormField(
                          initialValue: struttura ?? '',
                          decoration: const InputDecoration(labelText: 'Struttura'),
                          onChanged: (v) => struttura = v.isNotEmpty ? v : null,
                        ),
                        SizedBox(height: spazio),
                        TextFormField(
                          initialValue: indirizzo ?? '',
                          decoration: const InputDecoration(labelText: 'Indirizzo'),
                          onChanged: (v) => indirizzo = v.isNotEmpty ? v : null,
                        ),
                        SizedBox(height: _spazioVerticale(context, 16)),
                        // Orario e intervallo dentro la scheda, prima dei
                        // giorni: la finestra non chiede più l'orologio
                        // all'apertura e si vede subito cosa si modifica.
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => scegliOrario(inizio: true),
                                child: Text('Inizio ${orarioInizio.formatTime()}'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => scegliOrario(inizio: false),
                                child: Text('Fine ${orarioFine.formatTime()}'),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: _spazioVerticale(context, 16)),
                        const Text('Giorni della settimana:'),
                        Wrap(
                          spacing: 8,
                          children: GiornoSettimana.values.map((giorno) {
                            final isSelected = giorniSelezionati.contains(giorno);
                            return FilterChip(
                              label: Text(giorno.label.substring(0, 2)),
                              selected: isSelected,
                              onSelected: (selected) {
                                setDialogState(() {
                                  if (selected) {
                                    giorniSelezionati.add(giorno);
                                  } else {
                                    giorniSelezionati.remove(giorno);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, null), child: const Text('Annulla')),
            TextButton(
              onPressed: () {
                if (selectedDistretto != null &&
                    selectedZonaId != null &&
                    selectedIdArea != null) {
                  Navigator.pop(context, {
                    'distrettoId': selectedDistretto,
                    'zonaId': selectedZonaId,
                    'struttura': struttura,
                    'indirizzo': indirizzo,
                    'tempoVisitaMinuti': tempoVisitaMinuti,
                    'minutiInizio': orarioInizio.hour * 60 + orarioInizio.minute,
                    'minutiFine': orarioFine.hour * 60 + orarioFine.minute,
                    'giorniSettimana': giorniSelezionati.isEmpty ? null : giorniSelezionati,
                    'isFittizia': isDisattivata,
                    'idArea': selectedIdArea,
                  });
                }
              },
              child: const Text('Salva'),
            ),
          ],
        );
      },
    );

    if (result != null && mounted) {
      setState(() {
        _fasce[index] = fascia.copyWith(
          minutiInizio: result['minutiInizio'] as int,
          minutiFine: result['minutiFine'] as int,
          distrettoId: result['distrettoId'] as int,
          zonaId: result['zonaId'] as String,
          struttura: result['struttura'] as String?,
          indirizzo: result['indirizzo'] as String?,
          tempoVisitaMinuti: result['tempoVisitaMinuti'] as int?,
          idArea: result['idArea'] as String?,
          giorniSettimana: result['giorniSettimana'] as List<GiornoSettimana>?,
          isFittizia: result['isFittizia'] as bool? ?? false,
        );
        _modificheLocali = true;
      });
    }
  }

  /// Chiede conferma quando si esce dalla scheda con modifiche non salvate.
  ///
  /// Le fasce di un medico nuovo hanno un id effimero e una foreign key sul
  /// medico: non si possono scrivere prima del "Salva" finale, quindi restano
  /// in memoria fino a quel momento. Lo stesso vale per l'anagrafica. Senza
  /// questo avviso, tornare indietro perderebbe tutto senza dirlo.
  Future<void> _confermaUscita() async {
    final esci = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Modifiche non salvate'),
        content: const Text(
          'Hai modifiche non salvate: fasce orarie e anagrafica del medico '
          'verranno scritte solo premendo "Salva".\n\n'
          'Vuoi uscire senza salvare?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Continua a modificare'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Esci senza salvare'),
          ),
        ],
      ),
    );
    if (esci == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _salva() async {
    if (!_formKey.currentState!.validate()) return;

    final medicoId = widget.medico?.id ?? const Uuid().v4();

    // Salviamo il medico (solo nome, specializzazione, periodicità, annotazioni, prodotti)
    final nuovoMedico = (widget.medico ?? Medico(
      id: medicoId,
      nome: '',
      specializzazioneId: '',
      periodicitaGiorni: 30,
    )).copyWith(
      nome: _nomeCtrl.text,
      specializzazioneId: _selectedSpecializzazioneId!,
      periodicitaGiorni: int.parse(_periodicitaCtrl.text),
      annotazioni: _annotazioniCtrl.text.isNotEmpty ? _annotazioniCtrl.text : null,
      telefono: _telefonoCtrl.text.isNotEmpty ? _telefonoCtrl.text : null,
      email: _emailCtrl.text.trim().isNotEmpty ? _emailCtrl.text.trim() : null,
      prodotti: _prodottiCtrl.text.isNotEmpty ? _prodottiCtrl.text : null,
      disattivato: _disattivato,
    );

    // `synced == false` significa che il medico è in coda ma non ancora
    // confermato dal server: il messaggio deve dirlo, non "completato".
    var tuttoSincronizzato = true;
    try {
      final medicoResult = await ref.read(salvaMedicoProvider)(nuovoMedico);
      tuttoSincronizzato = medicoResult.synced;

      // Salviamo le fasce orarie nella collection separata
      for (final fascia in _fasce) {
        final fasciaConId = (fascia.id == null || fascia.id!.isEmpty)
            ? fascia.copyWith(id: const Uuid().v4(), idMedico: medicoId)
            : fascia.copyWith(idMedico: medicoId);
        final fasciaResult = await ref.read(salvaFasciaOrariaProvider)(fasciaConId);
        tuttoSincronizzato = tuttoSincronizzato && fasciaResult.synced;
      }

      // Cancellazioni richieste durante la sessione: partono ORA, dopo il
      // medico e le altre fasce, così l'ordine resta coerente. Una fascia con
      // appuntamenti collegati viene rifiutata dal database (foreign key) e
      // l'errore risale: nessuna cancellazione a cascata scritta nell'app.
      for (final id in _fasceDaEliminare) {
        final result = await ref.read(eliminaFasciaOrariaProvider)(id);
        tuttoSincronizzato = tuttoSincronizzato && result.synced;
      }
      _fasceDaEliminare.clear();
    } on DataException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    // Le modifiche locali sono state scritte: da qui in poi una consegna del
    // server può (e deve) tornare a pilotare la lista, e l'uscita è libera.
    _modificheLocali = false;
    _salvato = true;

    // Rilegge le fasce PRIMA di chiudere la schermata.
    //
    // `invalidate` da solo non basta: marca il provider da rileggere ma
    // continua a restituire l'istantanea precedente finché la rete non
    // risponde. Chiudendo subito, chi riapre la scheda nei millisecondi
    // successivi trovava il valore vecchio e lo copiava in `_fasce`, dove
    // restava: la modifica sembrava persa finché non si salvava una seconda
    // volta. Attendere il `future` dopo l'invalidate chiude quella finestra:
    // quando si chiude, il provider contiene già il dato nuovo.
    ref.invalidate(fasceOrarieMedicoProvider(medicoId));
    try {
      await ref.read(fasceOrarieMedicoProvider(medicoId).future);
    } on DataException {
      // Scrittura già confermata: se la rilettura fallisce la schermata si
      // chiude comunque e il prossimo accesso riallineerà la lista. Non è un
      // errore da mostrare: non si è perso nulla.
    }

    _completaSalvataggio(sincronizzato: tuttoSincronizzato);
  }

  void _completaSalvataggio({bool sincronizzato = true}) {
    ref.invalidate(mediciProvider);
    ref.invalidate(calendarioProvider);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(sincronizzato
              ? 'Salvataggio completato'
              : 'Salvato. In attesa di connessione per sincronizzare.'),
        ),
      );
      Navigator.of(context).pop();
    }
  }

  /// Elimina il medico (icona cestino in alto a destra).
  ///
  /// Chiede SEMPRE conferma prima di toccare la tabella: l'icona è in app bar
  /// e un tocco per sbaglio non deve cancellare nulla. Se restano appuntamenti
  /// o fasce collegate è il database a rifiutare (foreign key `ON DELETE
  /// RESTRICT`) e l'errore risale all'utente.
  Future<void> _elimina() async {
    if (widget.medico == null) return;

    final conferma = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confermi l\'eliminazione?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Il medico ${widget.medico!.nomeCompleto} verrà rimosso.'),
            const SizedBox(height: 12),
            const Text(
              'L\'eliminazione è possibile solo se il medico non ha più '
              'appuntamenti né fasce orarie collegate: in quel caso il '
              'database la rifiuta e nessun dato viene toccato.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );

    if (conferma != true || !mounted) return;

    // Nessuna cancellazione a cascata scritta nell'app: si tenta solo la
    // rimozione del medico. Se restano record collegati, la foreign key
    // `ON DELETE RESTRICT` la blocca e l'errore risale all'utente.
    try {
      await ref.read(medicoRepositoryProvider).delete(widget.medico!.id);
      ref.invalidate(mediciProvider);
      if (!mounted) return;
      // Il medico non esiste più: uscire senza la conferma "modifiche non
      // salvate" (che non avrebbe più nulla da salvare).
      _salvato = true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Medico eliminato')),
      );
      Navigator.of(context).pop();
    } on DataException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }
}

/// Spaziatura verticale tra i campi di questa schermata e dei suoi dialoghi.
///
/// In verticale (telefono) si tolgono 4 px e si scende al massimo a 6: le
/// finestre sono basse e ogni riga recuperata evita uno scorrimento. In
/// orizzontale resta la spaziatura normale.
double _spazioVerticale(BuildContext context, [double normale = 12]) {
  if (MediaQuery.orientationOf(context) != Orientation.portrait) {
    return normale;
  }
  final stretto = normale - 4;
  return stretto < 6 ? 6 : stretto;
}

/// Dropdown per la selezione obbligatoria dell'area in una fascia oraria.
/// Riutilizzato nei 3 dialog dei dettagli fascia di [MedicoEditScreen].
class _AreaDropdownField extends ConsumerWidget {
  final String? value; // idArea selezionato (null se nessuno)
  final ValueChanged<String?> onChanged;

  const _AreaDropdownField({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final areeAsync = ref.watch(areaProvider);

    return areeAsync.when(
      data: (aree) {
        // Se il valore salvato non esiste più tra le aree, parti da null
        // per evitare l'errore del DropdownButton con value fuori dalla lista.
        final validValue =
            (value != null && aree.any((a) => a.id == value)) ? value : null;
        return DropdownButtonFormField<String>(
          value: validValue,
          isExpanded: true,
          // Solo il nome: il codice area occupava larghezza senza aiutare la
          // scelta e allungava le voci del menu.
          decoration: const InputDecoration(labelText: 'Area', isDense: true),
          items: aree.map((a) => DropdownMenuItem(
                value: a.id,
                child: Text(a.nome),
              )).toList(),
          onChanged: onChanged,
          validator: (v) => v == null ? 'Seleziona un\'area' : null,
        );
      },
      loading: () => const LinearProgressIndicator(),
      error: (_, __) => const Text('Errore caricamento aree'),
    );
  }
}