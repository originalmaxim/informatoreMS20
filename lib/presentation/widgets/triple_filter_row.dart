import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/models/area.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/zona.dart';
import 'package:informatoreMS20/presentation/providers/area_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretti_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/providers/stati_selezionati_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_provider.dart';
import 'package:informatoreMS20/presentation/providers/zone_selezionate_provider.dart';

/// Riga compatta con i filtri Distretti / Zone / Aree (+ Stati, opzionale),
/// condivisa tra le schermate Medici, Pianifica e Gestisci.
///
/// Ogni campo mostra solo la caption sul bordo e l'icona al centro (nessun
/// testo). L'icona si accentua quando il filtro ha delle selezioni attive e il
/// campo porta un badge con il numero di selezioni. Lo stato è condiviso: i
/// provider sono gli stessi usati dalle liste.
class TripleFilterRow extends ConsumerWidget {
  const TripleFilterRow({
    super.key,
    this.mostraFiltroStati = false,
    this.statiDisponibili = StatoCalendario.values,
  });

  /// Il filtro per stato ha senso solo dove si mostrano appuntamenti
  /// (Pianifica, Gestisci), non nella lista medici.
  final bool mostraFiltroStati;

  /// Stati offerti nel dialog del filtro. Pianifica mostra tutti quelli
  /// dell'enum; Gestisci ne passa una lista senza `proposto`, che lì non è
  /// un filtro utile (i proposti nascono dallo scheduler e si confermano da
  /// Pianifica).
  final List<StatoCalendario> statiDisponibili;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final distrettiSelezionati = ref.watch(distrettiSelezionatiProvider);
    final zoneSelezionate = ref.watch(zoneSelezionateProvider);
    final areeSelezionate = ref.watch(areeSelezionateProvider);
    final statiSelezionati = ref.watch(statiSelezionatiProvider);

    final filtri = <Widget>[
      _CompactFilterField(
        label: 'Distretti',
        icon: Icons.location_city_rounded,
        count: distrettiSelezionati.length,
        onTap: () => _showMultiSelectDialog<Distretto>(
          context: context,
          title: 'Seleziona distretti',
          itemsProvider: distrettoProvider,
          initialSelected: Set<Object>.from(distrettiSelezionati),
          idOf: (d) => d.codice,
          labelOf: (d) => _truncateLabel(d.campoDescrittivo),
          onApply: (selected) => ref
              .read(distrettiSelezionatiProvider.notifier)
              .replaceAll(selected.cast<int>()),
          onClear: () =>
              ref.read(distrettiSelezionatiProvider.notifier).clearAll(),
        ),
      ),
      _CompactFilterField(
        label: 'Zone',
        icon: Icons.map_rounded,
        count: zoneSelezionate.length,
        onTap: () => _showMultiSelectDialog<Zona>(
          context: context,
          title: 'Seleziona zone',
          itemsProvider: zoneProvider,
          initialSelected: Set<Object>.from(zoneSelezionate),
          idOf: (z) => z.id,
          labelOf: (z) => z.nome,
          onApply: (selected) => ref
              .read(zoneSelezionateProvider.notifier)
              .replaceAll(selected.cast<String>()),
          onClear: () => ref.read(zoneSelezionateProvider.notifier).clearAll(),
        ),
      ),
      _CompactFilterField(
        label: 'Aree',
        icon: Icons.grid_on_rounded,
        count: areeSelezionate.length,
        onTap: () => _showMultiSelectDialog<Area>(
          context: context,
          title: 'Seleziona aree',
          itemsProvider: areaProvider,
          initialSelected: Set<Object>.from(areeSelezionate),
          idOf: (a) => a.id,
          labelOf: (a) => a.nome,
          onApply: (selected) => ref
              .read(areeSelezionateProvider.notifier)
              .replaceAll(selected.cast<String>()),
          onClear: () => ref.read(areeSelezionateProvider.notifier).clearAll(),
        ),
      ),
      if (mostraFiltroStati)
        _CompactFilterField(
          label: 'Stato',
          icon: Icons.flag_rounded,
          count: statiSelezionati.length,
          onTap: () => _showMultiSelectDialog<StatoCalendario>(
            context: context,
            title: 'Seleziona stato appuntamento',
            itemsProvider: null,
            // Gli stati sono un enum: nessuna attesa, nessuna lettura.
            itemsFissi: statiDisponibili,
            // Solo gli stati offerti qui: una selezione di `proposto` fatta
            // in Pianifica non compare come voce fantasma, e un "Applica"
            // la toglie dal selezionato condiviso.
            initialSelected: Set<Object>.from(
              statiSelezionati.where(statiDisponibili.contains),
            ),
            idOf: (s) => s,
            labelOf: (s) => s.label,
            onApply: (selected) => ref
                .read(statiSelezionatiProvider.notifier)
                .replaceAll(selected.cast<StatoCalendario>()),
            onClear: () => ref.read(statiSelezionatiProvider.notifier).clearAll(),
          ),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          for (var i = 0; i < filtri.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(child: filtri[i]),
          ],
        ],
      ),
    );
  }

  /// Dialog multiselezione condiviso. L'id di ogni item identifica la
  /// selezione; gli oggetti selezionati vengono raccolti come Set<Object>.
  ///
  /// Gli item arrivano da [itemsProvider] (letto *dentro* il dialog, così la
  /// lista si popola da sola quando il caricamento finisce) oppure da
  /// [itemsFissi] per le liste che non richiedono I/O.
  Future<void> _showMultiSelectDialog<T>({
    required BuildContext context,
    required String title,
    required ProviderListenable<AsyncValue<List<T>>>? itemsProvider,
    List<T>? itemsFissi,
    required Set<Object> initialSelected,
    required Object Function(T item) idOf,
    required String Function(T item) labelOf,
    required void Function(Set<Object> selected) onApply,
    required VoidCallback onClear,
  }) async {
    final selected = Set<Object>.from(initialSelected);

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setStateDialog) {
            // `Consumer` e non `ref.watch` fuori dal build: il dialog resta
            // iscritto al provider e si ricostruisce quando i dati arrivano.
            // Con un AsyncValue catturato al momento del tap il dialog
            // restava in "loading" per sempre (il tap avviene prima che la
            // tabella sia mai stata letta in Pianifica o in Gestisci).
            Widget buildLista(List<T> items) {
              if (items.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('Nessun elemento disponibile'),
                );
              }
              return SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: items.map((item) {
                    final isSelected = selected.contains(idOf(item));
                    return CheckboxListTile(
                      title: Text(labelOf(item)),
                      value: isSelected,
                      onChanged: (v) {
                        setStateDialog(() {
                          if (v == true) {
                            selected.add(idOf(item));
                          } else {
                            selected.remove(idOf(item));
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              );
            }

            final fissi = itemsFissi;
            final provider = itemsProvider;
            final Widget content;
            if (fissi != null) {
              content = buildLista(fissi);
            } else {
              content = Consumer(
                builder: (ctx, consumerRef, _) {
                  final async = consumerRef.watch(provider!);
                  return async.when(
                    data: buildLista,
                    loading: () => const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    error: (err, _) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text('Errore caricamento: $err'),
                    ),
                  );
                },
              );
            }

            return AlertDialog(
              title: Text(title),
              content: SizedBox(
                width: double.maxFinite,
                child: content,
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    onClear();
                    Navigator.pop(ctx);
                  },
                  child: const Text('Pulisci'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Annulla'),
                ),
                FilledButton(
                  onPressed: () {
                    onApply(selected);
                    Navigator.pop(ctx);
                  },
                  child: const Text('Applica'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  static String _truncateLabel(String text) {
    final cleanText = text.replaceAll('\n', ' ').replaceAll('\r', '');
    return cleanText.length <= 20 ? cleanText : '${cleanText.substring(0, 20)}...';
  }
}

/// Campo compatto: caption sul bordo + icona centrata, nessun testo.
///
/// Con [count] > 0 il campo si accentua e mostra un badge col numero di
/// selezioni: è il segnale che un filtro è attivo.
class _CompactFilterField extends StatelessWidget {
  final String label;
  final IconData icon;
  final int count;
  final VoidCallback onTap;

  const _CompactFilterField({
    required this.label,
    required this.icon,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final active = count > 0;
    final color = active ? colorScheme.primary : colorScheme.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          border: Border.all(
            color: active ? colorScheme.primary : colorScheme.outlineVariant,
            width: active ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Icon(icon, size: 20, color: color),
            Positioned(
              top: 0,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                color: colorScheme.surface,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ),
            if (active)
              Positioned(
                top: -6,
                right: -6,
                child: Container(
                  constraints: const BoxConstraints(minWidth: 16),
                  height: 16,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$count',
                    style: TextStyle(
                      color: colorScheme.onPrimary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      height: 1,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
