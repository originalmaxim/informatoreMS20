import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/asl_provider.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';

class DistrettiScreen extends ConsumerStatefulWidget {
  const DistrettiScreen({super.key});

  @override
  ConsumerState<DistrettiScreen> createState() => _DistrettiScreenState();
}

class _DistrettiScreenState extends ConsumerState<DistrettiScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nomeCtrl;
  late final TextEditingController _descrizioneCtrl;
  late final TextEditingController _nrDistrettoCtrl;
  late final TextEditingController _searchCtrl;
  int? _selectedCodiceAsl;
  String _searchQuery = '';

  /// Distretto in modifica: `null` quando il dialog sta creando un nuovo
  /// record. Serve solo a distinguere i due casi, il codice non cambia mai.
  Distretto? _inModifica;

  @override
  void initState() {
    super.initState();
    _nomeCtrl = TextEditingController();
    _descrizioneCtrl = TextEditingController();
    _nrDistrettoCtrl = TextEditingController();
    _searchCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _nomeCtrl.dispose();
    _descrizioneCtrl.dispose();
    _nrDistrettoCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _salvaDistretto() async {
    // Il chiamante ha già validato: il controllo resta per sicurezza, ma non
    // deve far esplodere il caso in cui il Form sia già stato smontato.
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedCodiceAsl == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Seleziona un\'ASL')),
      );
      return;
    }

    final esistente = _inModifica;
    final nrDistretto = int.parse(_nrDistrettoCtrl.text);

    // Il codice non cambia MAI in modifica: è la chiave primaria e il valore
    // puntato da `fasceOrarie.distrettoId`, quindi riscriverlo romperebbe i
    // riferimenti (e il vincolo `on delete restrict` bloccherebbe
    // l'eliminazione+reinserimento). In creazione invece va calcolato, e per
    // farlo serve la lista completa: senza, si rischia di sovrascrivere un
    // distretto esistente.
    final int codice;
    if (esistente != null) {
      codice = esistente.codice;
    } else {
      final distrettiAsync = ref.read(distrettoProvider);
      if (!distrettiAsync.hasValue) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(distrettiAsync.hasError
                ? 'Impossibile salvare: ${distrettiAsync.error}'
                : 'Attendere il caricamento dei distretti.'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
        return;
      }
      final distrettiList = distrettiAsync.requireValue;
      codice = distrettiList.isEmpty
          ? 1
          : (distrettiList.map((d) => d.codice).reduce((a, b) => a > b ? a : b) + 1);
    }

    final distretto = Distretto(
      codice: codice,
      nrDistretto: nrDistretto,
      nome: _nomeCtrl.text.trim(),
      descrizione: _descrizioneCtrl.text.trim(),
      codiceAsl: _selectedCodiceAsl!,
    );

    // Aggiornamento: `update`, che riscrive solo i campi del form e lascia il
    // codice dov'è. Creazione: `save` (upsert).
    final inModifica = esistente != null;
    try {
      final result = inModifica
          ? await ref.read(aggiornaDistrettoProvider)(distretto)
          : await ref.read(salvaDistrettoProvider)(distretto);
      _azzeraForm();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.synced
                ? (inModifica ? 'Distretto aggiornato' : 'Distretto salvato')
                : 'Salvato. In attesa di connessione per sincronizzare.'),
          ),
        );
      }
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

  Future<void> _eliminaDistretto(Distretto distretto) async {
    final conferma = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confermi l\'eliminazione?'),
        content: Text('Il distretto "${distretto.etichetta}" verrà rimosso.'),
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

    if (conferma == true && mounted) {
      try {
        await ref.read(eliminaDistrettoProvider)(distretto.codice);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Distretto eliminato')),
        );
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

  /// Svuota il form e chiude l'eventuale modifica in corso.
  /// Chiamata anche dopo un await: `mounted` evita il setState su uno State
  /// già smontato.
  void _azzeraForm() {
    _nomeCtrl.clear();
    _descrizioneCtrl.clear();
    _nrDistrettoCtrl.clear();
    if (!mounted) return;
    setState(() {
      _selectedCodiceAsl = null;
      _inModifica = null;
    });
  }

  /// Apre il dialog. Con [distretto] valorizzato il dialog è in modifica:
  /// i campi sono precompilati e il codice (chiave primaria) è di sola lettura.
  void _mostraDialogDistretto({Distretto? distretto}) {
    _inModifica = distretto;
    if (distretto != null) {
      _nrDistrettoCtrl.text = distretto.nrDistretto.toString();
      _nomeCtrl.text = distretto.nome;
      _descrizioneCtrl.text = distretto.descrizione;
      _selectedCodiceAsl = distretto.codiceAsl;
    } else {
      _azzeraForm();
    }

    showDialog(
      context: context,
      builder: (context) {
        final inModifica = distretto != null;
        return AlertDialog(
          title: Text(inModifica ? 'Modifica Distretto' : 'Aggiungi Distretto'),
          // `maxWidth` per allargare il dialog dove c'è spazio (desktop/web).
          constraints: const BoxConstraints(maxWidth: 460),
          content: SizedBox(
            // `double.maxFinite` = tutta la larghezza concessa dal dialog:
            // senza, la Column si dimensiona sul contenuto più stretto.
            width: double.maxFinite,
            // Lo scroll evita l'overflow quando si apre la tastiera.
            child: SingleChildScrollView(
              child: Consumer(
                builder: (context, ref, _) {
                  final aslAsync = ref.watch(aslProvider);

                  return Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Il codice identifica il distretto ed è ciò che le
                        // fasce orarie referenziano: in modifica si mostra e
                        // basta.
                        if (distretto != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: InputDecorator(
                              decoration: const InputDecoration(
                                labelText: 'Codice distretto',
                                border: OutlineInputBorder(),
                                prefixIcon: Icon(Icons.tag_rounded),
                                helperText:
                                    'Non modificabile: le fasce orarie lo usano come riferimento',
                              ),
                              child: Text('${distretto.codice}'),
                            ),
                          ),
                        TextFormField(
                          controller: _nrDistrettoCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nr Distretto',
                          ),
                          keyboardType: TextInputType.number,
                          validator: (v) =>
                              v?.isEmpty ?? true ? 'Campo obbligatorio' : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _nomeCtrl,
                          // Nome breve: una riga sola. È quello che si legge
                          // nelle liste e nei filtri, dove lo spazio è poco.
                          decoration: const InputDecoration(
                            labelText: 'Nome',
                            helperText: 'Nome breve mostrato in liste e filtri',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) =>
                              v?.trim().isEmpty ?? true ? 'Campo obbligatorio' : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _descrizioneCtrl,
                          // Descrizione estesa: multi-riga, cresce col testo.
                          minLines: 3,
                          maxLines: null,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          decoration: const InputDecoration(
                            labelText: 'Descrizione',
                            alignLabelWithHint: true,
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) =>
                              v?.trim().isEmpty ?? true ? 'Campo obbligatorio' : null,
                        ),
                        const SizedBox(height: 16),
                        aslAsync.when(
                          data: (aslList) {
                            if (aslList.isEmpty) {
                              return const Text(
                                'Nessuna ASL disponibile. Aggiungine una prima.',
                                style: TextStyle(color: Colors.red),
                              );
                            }

                            return DropdownButtonFormField<int>(
                              // Il dialog è ricreato a ogni apertura: in
                              // modifica il campo parte dalla ASL del distretto.
                              initialValue: _selectedCodiceAsl,
                              decoration:
                                  const InputDecoration(labelText: 'ASL'),
                              items: aslList
                                  .map((asl) => DropdownMenuItem(
                                        value: asl.codice,
                                        child: Text(asl.descrizione),
                                      ))
                                  .toList(),
                              onChanged: (v) =>
                                  setState(() => _selectedCodiceAsl = v),
                              validator: (v) =>
                                  v == null ? 'Seleziona un\'ASL' : null,
                            );
                          },
                          loading: () => const LinearProgressIndicator(),
                          error: (_, __) =>
                              const Text('Errore nel caricamento ASL'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _azzeraForm();
              },
              child: const Text('Annulla'),
            ),
            TextButton(
              onPressed: () {
                // Validazione PRIMA di chiudere: con errori il dialog resta
                // aperto e i dati inseriti non vanno persi.
                if (!(_formKey.currentState?.validate() ?? false)) return;
                Navigator.pop(context);
                _salvaDistretto();
              },
              child: const Text('Salva'),
            ),
          ],
        );
      },
    );
  }

  /// Filtro libero: confronta il nome (e il numero del distretto, che la
  /// lista mostra accanto) con la query normalizzata in minuscolo.
  bool _corrisponde(Distretto d) {
    if (_searchQuery.isEmpty) return true;
    final testo = '${d.nrDistretto} ${d.nome} ${d.campoDescrittivo}'
        .toLowerCase();
    return testo.contains(_searchQuery);
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        controller: _searchCtrl,
        onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
        decoration: InputDecoration(
          hintText: 'Cerca distretto per nome...',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Pulisci',
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          filled: true,
          fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide:
                BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final distrettiAsync = ref.watch(distrettoProvider);
    final aslAsync = ref.watch(aslProvider);

    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('Distretti'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Aggiungi distretto',
            onPressed: _mostraDialogDistretto,
          ),
        ],
      ),
      body: distrettiAsync.when(
        data: (distrettiList) {
          if (distrettiList.isEmpty) {
            return const Center(child: Text('Nessun distretto presente'));
          }

          final filtrati = distrettiList.where(_corrisponde).toList();

          return Column(
            children: [
              _buildSearchBar(),
              Expanded(
                child: filtrati.isEmpty
                    ? const Center(child: Text('Nessun distretto trovato'))
                    : ListView.separated(
                        itemCount: filtrati.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final distretto = filtrati[index];

                          String? aslDescrizione;
                          if (aslAsync.hasValue) {
                            aslDescrizione = aslAsync.valueOrNull
                                ?.firstWhere((a) => a.codice == distretto.codiceAsl)
                                .descrizione;
                          }

                          return ListTile(
                            title: Text(distretto.campoDescrittivo),
                            subtitle: Text(
                                'ASL: ${aslDescrizione ?? "Codice ${distretto.codiceAsl}"}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.edit, color: Colors.blue),
                                  tooltip: 'Modifica',
                                  onPressed: () =>
                                      _mostraDialogDistretto(distretto: distretto),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete, color: Colors.red),
                                  tooltip: 'Elimina',
                                  onPressed: () => _eliminaDistretto(distretto),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Errore: $err')),
      ),
    );
  }
}