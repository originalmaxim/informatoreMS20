import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/asl.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/asl_provider.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';

class AslScreen extends ConsumerStatefulWidget {
  const AslScreen({super.key});

  @override
  ConsumerState<AslScreen> createState() => _AslScreenState();
}

class _AslScreenState extends ConsumerState<AslScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _descrizioneCtrl;

  /// ASL in modifica: `null` quando il dialog sta creando un nuovo record.
  /// Serve solo a distinguere i due casi, il codice non cambia mai.
  Asl? _inModifica;

  @override
  void initState() {
    super.initState();
    _descrizioneCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _descrizioneCtrl.dispose();
    super.dispose();
  }

  Future<void> _salvaAsl() async {
    // Il chiamante ha già validato: il controllo resta per sicurezza, ma non
    // deve far esplodere il caso in cui il Form sia già stato smontato.
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final esistente = _inModifica;

    // Il codice non cambia MAI in modifica: è la chiave primaria e il valore
    // puntato da `distretti.codiceAsl`, quindi riscriverlo romperebbe i
    // riferimenti (e il vincolo `on delete restrict` bloccherebbe
    // l'eliminazione+reinserimento). In creazione va calcolato, e per farlo
    // serve la lista completa: senza, si rischia di sovrascrivere una ASL.
    final int codice;
    if (esistente != null) {
      codice = esistente.codice;
    } else {
      final aslAsync = ref.read(aslProvider);
      if (!aslAsync.hasValue) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(aslAsync.hasError
                ? 'Impossibile salvare: ${aslAsync.error}'
                : 'Attendere il caricamento delle ASL.'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
        return;
      }
      final aslList = aslAsync.requireValue;
      codice = aslList.isEmpty
          ? 1
          : (aslList.map((a) => a.codice).reduce((a, b) => a > b ? a : b) + 1);
    }

    final asl = Asl(
      codice: codice,
      descrizione: _descrizioneCtrl.text,
    );

    // Aggiornamento: `update`, che riscrive solo la descrizione e lascia il
    // codice dov'è. Creazione: `save` (upsert).
    final inModifica = esistente != null;
    try {
      final result = inModifica
          ? await ref.read(aggiornaAslProvider)(asl)
          : await ref.read(salvaAslProvider)(asl);
      _descrizioneCtrl.clear();
      if (mounted) setState(() => _inModifica = null);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.synced
                ? (inModifica ? 'ASL aggiornata' : 'ASL salvata')
                : 'Salvata. In attesa di connessione per sincronizzare.'),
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

  Future<void> _eliminaAsl(Asl asl) async {
    final conferma = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confermi l\'eliminazione?'),
        content: Text('L\'ASL "${asl.descrizione}" verrà rimossa.'),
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
        await ref.read(eliminaAslProvider)(asl.codice);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ASL eliminata')),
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

  /// Apre il dialog. Con [asl] valorizzata il dialog è in modifica: la
  /// descrizione è precompilata e il codice (chiave primaria) è di sola
  /// lettura.
  void _mostraDialogAsl({Asl? asl}) {
    _inModifica = asl;
    _descrizioneCtrl.text = asl?.descrizione ?? '';

    showDialog(
      context: context,
      builder: (context) {
        final inModifica = asl != null;
        return AlertDialog(
          title: Text(inModifica ? 'Modifica ASL' : 'Aggiungi ASL'),
          content: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Il codice identifica la ASL ed è ciò che i distretti
                // referenziano: in modifica si mostra e basta.
                if (asl != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Codice ASL',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.tag_rounded),
                        helperText: 'Non modificabile: i distretti lo usano come riferimento',
                      ),
                      child: Text('${asl.codice}'),
                    ),
                  ),
                TextFormField(
                  controller: _descrizioneCtrl,
                  decoration: const InputDecoration(labelText: 'Descrizione'),
                  validator: (v) =>
                      v?.isEmpty ?? true ? 'Campo obbligatorio' : null,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _descrizioneCtrl.clear();
                if (mounted) setState(() => _inModifica = null);
              },
              child: const Text('Annulla'),
            ),
            TextButton(
              onPressed: () {
                // Validazione PRIMA di chiudere: con errori il dialog resta
                // aperto e i dati inseriti non vanno persi.
                if (!(_formKey.currentState?.validate() ?? false)) return;
                Navigator.pop(context);
                _salvaAsl();
              },
              child: const Text('Salva'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final aslAsync = ref.watch(aslProvider);

    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('ASL'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Aggiungi ASL',
            onPressed: _mostraDialogAsl,
          ),
        ],
      ),
      body: aslAsync.when(
        data: (aslList) {
          if (aslList.isEmpty) {
            return const Center(child: Text('Nessuna ASL presente'));
          }

          return ListView.separated(
            itemCount: aslList.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final asl = aslList[index];
              return ListTile(
                title: Text(asl.descrizione),
                subtitle: Text('Codice: ${asl.codice}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit, color: Colors.blue),
                      tooltip: 'Modifica',
                      onPressed: () => _mostraDialogAsl(asl: asl),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete, color: Colors.red),
                      tooltip: 'Elimina',
                      onPressed: () => _eliminaAsl(asl),
                    ),
                  ],
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Errore: $err')),
      ),
    );
  }
}