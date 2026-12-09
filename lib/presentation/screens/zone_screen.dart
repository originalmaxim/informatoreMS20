import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:uuid/uuid.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';

class ZoneScreen extends ConsumerStatefulWidget {
  const ZoneScreen({super.key});

  @override
  ConsumerState<ZoneScreen> createState() => _ZoneScreenState();
}

class _ZoneScreenState extends ConsumerState<ZoneScreen> {
  late final TextEditingController _searchCtrl;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Filtro libero: confronta il nome della zona con la query normalizzata
  /// in minuscolo.
  bool _corrisponde(Zona zona) {
    if (_searchQuery.isEmpty) return true;
    return zona.nome.toLowerCase().contains(_searchQuery);
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: TextField(
        controller: _searchCtrl,
        onChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
        decoration: InputDecoration(
          hintText: 'Cerca zona per nome...',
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
    final zoneAsync = ref.watch(zoneProvider);

    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('Zone'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Aggiungi zona',
            onPressed: () => _aggiungiDZone(context, ref),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.refresh(zoneProvider),
          ),
        ],
      ),
      body: zoneAsync.when(
        data: (zone) {
          if (zone.isEmpty) {
            return const Center(child: Text('Nessuna zona registrata'));
          }

          final filtrate = zone.where(_corrisponde).toList();

          return Column(
            children: [
              _buildSearchBar(),
              Expanded(
                child: filtrate.isEmpty
                    ? const Center(child: Text('Nessuna zona trovata'))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        itemCount: filtrate.length,
                        itemBuilder: (context, index) {
                          final zona = filtrate[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: ListTile(
                              leading: Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: zona.colore,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              title: Text(zona.nome),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit, size: 20),
                                    onPressed: () => _modificaZona(context, ref, zona),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete,
                                        size: 20, color: Colors.red),
                                    onPressed: () => _eliminaZona(context, ref, zona),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Errore: $err'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.refresh(zoneProvider),
                child: const Text('Riprova'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _aggiungiDZone(BuildContext context, WidgetRef ref) {
    final _nomeCtrl = TextEditingController();
    final _coloreCtrl = TextEditingController(text: '#4ECDC4');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Aggiungi Zona'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nomeCtrl,
              decoration: const InputDecoration(labelText: 'Nome'),
            ),
            TextField(
              controller: _coloreCtrl,
              decoration: const InputDecoration(labelText: 'Colore (hex)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () async {
              if (_nomeCtrl.text.isNotEmpty) {
                final zona = Zona(
                  id: const Uuid().v4(),
                  nome: _nomeCtrl.text,
                  coloreHex: _coloreCtrl.text,
                );
                try {
                  await ref.read(salvaZonaProvider)(zona);
                  if (context.mounted) Navigator.pop(context);
                } on DataException catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(e.message),
                      backgroundColor: Theme.of(context).colorScheme.error,
                    ),
                  );
                }
              }
            },
            child: const Text('Salva'),
          ),
        ],
      ),
    );
  }

  void _modificaZona(BuildContext context, WidgetRef ref, Zona zona) {
    final _nomeCtrl = TextEditingController(text: zona.nome);
    final _coloreCtrl = TextEditingController(text: zona.coloreHex);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modifica Zona'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nomeCtrl,
              decoration: const InputDecoration(labelText: 'Nome'),
            ),
            TextField(
              controller: _coloreCtrl,
              decoration: const InputDecoration(labelText: 'Colore (hex)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () async {
              if (_nomeCtrl.text.isNotEmpty) {
                final zonaAggiornata = zona.copyWith(
                  nome: _nomeCtrl.text,
                  coloreHex: _coloreCtrl.text,
                );
                try {
                  await ref.read(salvaZonaProvider)(zonaAggiornata);
                  if (context.mounted) Navigator.pop(context);
                } on DataException catch (e) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(e.message),
                      backgroundColor: Theme.of(context).colorScheme.error,
                    ),
                  );
                }
              }
            },
            child: const Text('Salva'),
          ),
        ],
      ),
    );
  }

  void _eliminaZona(BuildContext context, WidgetRef ref, Zona zona) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confermi?'),
        content: Text('Vuoi eliminare la zona "${zona.nome}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () async {
              try {
                await ref.read(eliminaZonaProvider)(zona.id);
                if (context.mounted) Navigator.pop(context);
              } on DataException catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(e.message),
                    backgroundColor: Theme.of(context).colorScheme.error,
                  ),
                );
              }
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
  }
}
