import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';

class AreeScreen extends ConsumerStatefulWidget {
  const AreeScreen({super.key});

  @override
  ConsumerState<AreeScreen> createState() => _AreeScreenState();
}

class _AreeScreenState extends ConsumerState<AreeScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nomeCtrl;
  late final TextEditingController _descrizioneCtrl;
  late final TextEditingController _searchCtrl;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _nomeCtrl = TextEditingController();
    _descrizioneCtrl = TextEditingController();
    _searchCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _nomeCtrl.dispose();
    _descrizioneCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _salvaArea() async {
    if (!_formKey.currentState!.validate()) return;

    final codice = ref.read(prossimoCodiceAreaProvider);
    final area = Area(
      id: Area.formattaCodice(codice),
      nome: _nomeCtrl.text.trim(),
      descrizione: _descrizioneCtrl.text.trim(),
    );

    try {
      final result = await ref.read(salvaAreaProvider)(area);
      _nomeCtrl.clear();
      _descrizioneCtrl.clear();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.synced
                ? 'Area salvata'
                : 'Area salvata. In attesa di connessione per sincronizzare.'),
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

  Future<void> _modificaArea(Area area) async {
    final nomeCtrl = TextEditingController(text: area.nome);
    final descrCtrl = TextEditingController(text: area.descrizione);
    final risultato = await showDialog<(String, String)>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modifica Area'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nomeCtrl,
              decoration: const InputDecoration(
                labelText: 'Nome area',
                helperText: 'Nome breve mostrato in liste e filtri',
              ),
              autofocus: true,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: descrCtrl,
              minLines: 3,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                labelText: 'Descrizione',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(context, (nomeCtrl.text, descrCtrl.text)),
            child: const Text('Salva'),
          ),
        ],
      ),
    );
    nomeCtrl.dispose();
    descrCtrl.dispose();

    if (risultato != null && risultato.$1.trim().isNotEmpty && mounted) {
      try {
        await ref.read(salvaAreaProvider)(Area(
              id: area.id,
              nome: risultato.$1.trim(),
              descrizione: risultato.$2.trim(),
            ));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Area aggiornata')),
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

  Future<void> _eliminaArea(Area area) async {
    final conferma = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confermi l\'eliminazione?'),
        content: Text('L\'area "${area.etichetta}" (${area.id}) verrà rimossa.'),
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
        await ref.read(eliminaAreaProvider)(area.id);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Area eliminata')),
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

  void _mostraDialogAggiungi() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Aggiungi Area'),
        content: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Codice area calcolato automaticamente (solo informativo)
              Consumer(
                builder: (context, ref, _) {
                  final codice = ref.watch(prossimoCodiceAreaProvider);
                  return Text(
                    'Codice area: ${Area.formattaCodice(codice)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  );
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nomeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nome area',
                  helperText: 'Nome breve mostrato in liste e filtri',
                ),
                validator: (v) => v?.isEmpty ?? true ? 'Campo obbligatorio' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descrizioneCtrl,
                minLines: 3,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                decoration: const InputDecoration(
                  labelText: 'Descrizione',
                  alignLabelWithHint: true,
                ),
                validator: (v) => v?.isEmpty ?? true ? 'Campo obbligatorio' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _salvaArea();
            },
            child: const Text('Salva'),
          ),
        ],
      ),
    );
  }

  /// Filtro libero: confronta il nome (e il codice, che la lista mostra come
  /// sottotitolo) con la query normalizzata in minuscolo.
  bool _corrisponde(Area area) {
    if (_searchQuery.isEmpty) return true;
    return '${area.nome} ${area.id}'.toLowerCase().contains(_searchQuery);
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        controller: _searchCtrl,
        onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
        decoration: InputDecoration(
          hintText: 'Cerca area per nome...',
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
    final areeAsync = ref.watch(areaProvider);

    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('Aree'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Aggiungi area',
            onPressed: _mostraDialogAggiungi,
          ),
        ],
      ),
      body: areeAsync.when(
        data: (aree) {
          if (aree.isEmpty) {
            return const Center(child: Text('Nessuna area presente'));
          }

          final filtrate = aree.where(_corrisponde).toList();

          return Column(
            children: [
              _buildSearchBar(),
              Expanded(
                child: filtrate.isEmpty
                    ? const Center(child: Text('Nessuna area trovata'))
                    : ListView.separated(
                        itemCount: filtrate.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final area = filtrate[index];
                          final isProtetta = area.id == Area.idNonGeolocalizzato;
                          return ListTile(
                            title: Text(area.nome),
                            subtitle: Text(
                              'Codice: ${area.id}\n${area.descrizione}',
                            ),
                            isThreeLine: area.descrizione.trim().isNotEmpty,
                            trailing: isProtetta
                                ? const Icon(Icons.lock_outline, color: Colors.grey)
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.edit, color: Colors.blue),
                                        onPressed: () => _modificaArea(area),
                                        tooltip: 'Modifica',
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete, color: Colors.red),
                                        onPressed: () => _eliminaArea(area),
                                        tooltip: 'Elimina',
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