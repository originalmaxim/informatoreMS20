import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/data/preferences/preferenze_store.dart';
import 'package:informatoreMS20/presentation/providers/preferenze_provider.dart';
import 'package:informatoreMS20/presentation/providers/utente_provider.dart';

/// Regressione: il numero di medici per giorno non deve più perdersi al
/// riavvio. È salvato nello store delle preferenze con chiave `<utente>:...`,
/// quindi utenti diversi hanno valori diversi.
void main() {
  test('il valore salvato sopravvive a un nuovo container', () async {
    final store = PreferenzeMemoria();

    // Prima "sessione": l'utente imposta 12 medici per giorno.
    final primo = ProviderContainer(
      overrides: [preferenzeStoreProvider.overrideWithValue(store)],
    );
    addTearDown(primo.dispose);
    primo.read(maxMediciPerGiornoProvider.notifier).imposta(12);

    // Seconda "sessione", stesso store (su disco sarebbe il riavvio).
    final secondo = ProviderContainer(
      overrides: [preferenzeStoreProvider.overrideWithValue(store)],
    );
    addTearDown(secondo.dispose);

    expect(secondo.read(maxMediciPerGiornoProvider), 12);
  });

  test('senza valore salvato si parte dal default', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(
      container.read(maxMediciPerGiornoProvider),
      mediciPerGiornoPredefinito,
    );
  });

  test('la preferenza è separata per utente', () {
    final store = PreferenzeMemoria();

    final container = ProviderContainer(
      overrides: [preferenzeStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    container.read(utenteCorrenteProvider.notifier).imposta('infomsFS');
    container.read(maxMediciPerGiornoProvider.notifier).imposta(6);

    // Cambio utente: il valore dell'altro non deve trapelare.
    container.read(utenteCorrenteProvider.notifier).imposta('altroUtente');
    expect(
      container.read(maxMediciPerGiornoProvider),
      mediciPerGiornoPredefinito,
    );
    expect(store.leggi('infomsFS:mediciPerGiorno'), '6');
  });

  test('l\'utente di default è l\'indirizzo fisso e resta salvato', () {
    final store = PreferenzeMemoria();
    final container = ProviderContainer(
      overrides: [preferenzeStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);

    expect(container.read(utenteCorrenteProvider), utentePredefinito);
    expect(utentePredefinito, 'franco.savarese@libero.it');

    container.read(utenteCorrenteProvider.notifier).imposta('  ');
    // Un nome vuoto ricade sul predefinito: la chiave non è mai ''.
    expect(container.read(utenteCorrenteProvider), utentePredefinito);
    expect(store.leggi('utente'), utentePredefinito);
  });
}
