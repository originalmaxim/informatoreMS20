import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/categoria_prodotto.dart';
import 'package:informatoreMS20/data/repositories/catalogo_repository.dart';
import 'package:informatoreMS20/data/store/data_layer.dart';
import 'package:informatoreMS20/presentation/providers/prodotti_provider.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';

/// Regressione: il catalogo prodotti è fuori dal layer dati generale.
///
/// Le tabelle non stanno in `tableSpecs` (il sync manuale e il realtime non le
/// leggono) e `catalogoProvider` non osserva `datiVersionProvider`: un giro di
/// sincronizzazione o l'invalidazione di un altro provider non deve far
/// ripartire il download di tabelle e foto. La lettura parte solo all'apertura
/// della schermata Prodotti (o dal suo pulsante "Ricarica").
void main() {
  test('le tabelle del catalogo non stanno nel layer dati generale', () {
    final nomi = tableSpecs.map((s) => s.name).toSet();
    expect(nomi, isNot(contains('categorie')));
    expect(nomi, isNot(contains('prodotti')));
    expect(nomi, isNot(contains('varianti')));
  });

  test('un cambio di datiVersion non rilegge il catalogo', () async {
    var letture = 0;

    final container = ProviderContainer(
      overrides: [
        catalogoRepositoryProvider.overrideWith(
          (ref) => _RepositoryContaLetture(() => letture++),
        ),
      ],
    );
    addTearDown(container.dispose);

    // Il listener tiene vivo l'`autoDispose`: senza, ogni read ripartirebbe
    // per conto suo e il conteggio non proverebbe nulla.
    final sottoscrizione = container.listen(catalogoProvider, (_, _) {});
    addTearDown(sottoscrizione.close);

    await container.read(catalogoProvider.future);
    expect(letture, 1);

    // È ciò che fa `invalidateTables` a ogni flush riuscito.
    container.read(datiVersionProvider.notifier).state++;
    await Future<void>.delayed(Duration.zero);
    await container.read(catalogoProvider.future);

    expect(
      letture,
      1,
      reason: 'il catalogo deve rileggersi solo aprendo Prodotti o con Ricarica',
    );
  });

  test('l\'invalidazione esplicita (Ricarica) invece rilegge', () async {
    var letture = 0;

    final container = ProviderContainer(
      overrides: [
        catalogoRepositoryProvider.overrideWith(
          (ref) => _RepositoryContaLetture(() => letture++),
        ),
      ],
    );
    addTearDown(container.dispose);

    final sottoscrizione = container.listen(catalogoProvider, (_, _) {});
    addTearDown(sottoscrizione.close);

    await container.read(catalogoProvider.future);
    expect(letture, 1);

    container.invalidate(catalogoProvider);
    await container.read(catalogoProvider.future);

    expect(letture, 2);
  });
}

class _RepositoryContaLetture implements CatalogoRepository {
  _RepositoryContaLetture(this._onLettura);

  final void Function() _onLettura;

  @override
  Future<List<CategoriaProdotto>> getCatalogo() async {
    _onLettura();
    return const <CategoriaProdotto>[];
  }
}
