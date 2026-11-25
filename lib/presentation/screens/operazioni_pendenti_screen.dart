import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:informatoreMS20/data/local/mutation.dart';
import 'package:informatoreMS20/data/providers/local_store_provider.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';

/// Operazioni non sincronizzate: le `failed` (rifiutate dal server) più quelle
/// ancora `pending`.
///
/// "Scarta" è l'unico punto in cui una modifica viene persa per scelta
/// dell'utente: va sempre chiesto con una conferma esplicita.
class OperazioniPendentiScreen extends ConsumerStatefulWidget {
  const OperazioniPendentiScreen({super.key});

  @override
  ConsumerState<OperazioniPendentiScreen> createState() =>
      _OperazioniPendentiScreenState();
}

class _OperazioniPendentiScreenState
    extends ConsumerState<OperazioniPendentiScreen> {
  List<Mutation> _failed = const [];
  List<Mutation> _pending = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _carica();
  }

  Future<void> _carica() async {
    final local = ref.read(localStoreProvider);
    final failed = await local.failedMutations();
    final pending = await local.pendingMutations();
    if (!mounted) return;
    setState(() {
      _failed = failed;
      _pending = pending;
      _loading = false;
    });
  }

  Future<void> _riprova(Mutation m) async {
    final local = ref.read(localStoreProvider);
    await local.requeueFailed(m.id);
    await ref.read(mutationSyncProvider).flush();
    await _carica();
  }

  Future<void> _scarta(Mutation m) async {
    final conferma = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Scartare l\'operazione?'),
        content: const Text(
          'La modifica verrà persa definitivamente. L\'operazione è: '
          'questa scelta non è annullabile.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Scarta'),
          ),
        ],
      ),
    );
    if (conferma != true) return;
    final local = ref.read(localStoreProvider);
    await local.removeMutation(m.id);
    await _carica();
    // Aggiorna i conteggi mostrati nel banner.
    final sync = ref.read(mutationSyncProvider);
    await sync.flush();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Operazioni non sincronizzate'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _carica,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _carica,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_failed.isNotEmpty) ...[
                    _Sezione('Non sincronizzate (${_failed.length})'),
                    for (final m in _failed)
                      _MutationCard(
                        mutation: m,
                        azioni: [
                          TextButton.icon(
                            icon: const Icon(Icons.refresh, size: 18),
                            label: const Text('Riprova'),
                            onPressed: () => _riprova(m),
                          ),
                          TextButton.icon(
                            icon: const Icon(Icons.delete_outline, size: 18),
                            label: const Text('Scarta'),
                            style: TextButton.styleFrom(foregroundColor: Colors.red),
                            onPressed: () => _scarta(m),
                          ),
                        ],
                      ),
                  ],
                  if (_pending.isNotEmpty) ...[
                    _Sezione('In attesa di invio (${_pending.length})'),
                    for (final m in _pending)
                      _MutationCard(mutation: m, azioni: const []),
                  ],
                  if (_failed.isEmpty && _pending.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 64),
                      child: Center(
                        child: Text('Nessuna operazione in sospeso.'),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _Sezione extends StatelessWidget {
  const _Sezione(this.titolo);
  final String titolo;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Text(
        titolo.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
      ),
    );
  }
}

class _MutationCard extends StatelessWidget {
  const _MutationCard({required this.mutation, required this.azioni});

  final Mutation mutation;
  final List<Widget> azioni;

  String get _tipoLabel => switch (mutation.tipo) {
        TipoMutazione.upsert => 'salvataggio',
        TipoMutazione.update => 'modifica',
        TipoMutazione.delete || TipoMutazione.deleteWhere => 'eliminazione',
      };

  String get _riepilogo {
    final pk = mutation.rigaPk ?? mutation.filtroVal ?? '';
    return '${mutation.table} · $_tipoLabel · $pk';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isFailed = mutation.isFailed;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _riepilogo,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              _dataFormattata(mutation.createdAt),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            if (isFailed) ...[
              const SizedBox(height: 8),
              Text(
                mutation.ultimoErrore ?? 'Errore sconosciuto',
                style: TextStyle(fontSize: 13, color: cs.error),
              ),
              const SizedBox(height: 4),
              Text(
                'Tentativi: ${mutation.tentativi}',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ],
            if (azioni.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: azioni,
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _dataFormattata(DateTime d) {
    String due(int n) => n.toString().padLeft(2, '0');
    return '${due(d.day)}/${due(d.month)}/${d.year} ${due(d.hour)}:${due(d.minute)}';
  }
}