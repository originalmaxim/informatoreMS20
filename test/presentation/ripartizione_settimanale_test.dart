import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';

/// Regressione: sotto il Calendario il riepilogo del mese deve contare gli
/// appuntamenti della tabella (confermati + concordati, come i badge) e
/// ripartirli nelle settimane del calendario (lunedì → domenica) del mese
/// visualizzato, con la forma "24 visite nel mese, settimanali 5+5+5+4+1".
void main() {
  CalendarioAppuntamento app(DateTime data, StatoCalendario stato) {
    return CalendarioAppuntamento(
      id: '${data.toIso8601String()}-${stato.name}',
      medicoId: 'm1',
      data: data,
      stato: stato,
    );
  }

  Future<RipartizioneSettimanale> ripartizione(
    DateTime mese,
    List<CalendarioAppuntamento> lista,
  ) async {
    final container = ProviderContainer(
      overrides: [
        calendarioProvider.overrideWith((ref) async => lista),
      ],
    );
    addTearDown(container.dispose);
    // I contatori leggono `calendarioProvider` in modo sincrono: finché il
    // Future non è completo lo vedono in caricamento e contano zero. Va
    // atteso prima di leggere la ripartizione.
    await container.read(calendarioProvider.future);
    return container.read(ripartizioneSettimanaleProvider(mese));
  }

  test('dicembre 2026: 5 settimane da lunedì, i proposti non contano', () async {
    // Dicembre 2026 inizia di martedì: le settimane del calendario sono
    // 30/11-6/12, 7-13, 14-20, 21-27, 28/12-3/1. Il 30/11 non conta (mese
    // prima), il 1/12 e il 3/12 restano nella prima. Il 30/12 è nella quinta.
    final mese = DateTime(2026, 12, 1);
    final lista = [
      // settimana 1
      app(DateTime(2026, 12, 1, 9), StatoCalendario.concordato),
      app(DateTime(2026, 12, 3, 9), StatoCalendario.confermato),
      // settimana 2
      app(DateTime(2026, 12, 8, 9), StatoCalendario.concordato),
      // settimana 5
      app(DateTime(2026, 12, 30, 9), StatoCalendario.confermato),
      // proposto: non deve entrare nel conteggio
      app(DateTime(2026, 12, 30, 10), StatoCalendario.proposto),
      // mese diverso: fuori dalla ripartizione
      app(DateTime(2026, 11, 30, 9), StatoCalendario.concordato),
    ];

    final r = await ripartizione(mese, lista);

    expect(r.settimane, [2, 1, 0, 0, 1]);
    expect(r.totale, 4);
    expect(r.descrizione, '4 visite nel mese, settimanali 2+1+0+0+1');
  });

  test('febbraio 2027 (lunedì 1° febbraio): 4 settimane esatte', () async {
    // Febbraio 2027 inizia di lunedì e ha 28 giorni: cinque settimane del
    // calendario che tagliano il mese, ma qui contano solo 4 blocchi pieni
    // (1-7, 8-14, 15-21, 22-28) perché l'ultima riga del calendario arriva
    // al 28.
    final r = await ripartizione(DateTime(2027, 2, 1), const []);
    expect(r.settimane, [0, 0, 0, 0]);
    expect(r.descrizione, '0 visite nel mese, settimanali 0+0+0+0');
  });

  test('il confine è il lunedì: domenica e lunedì successivo sono in '
      'settimane diverse', () async {
    // 6/12/2026 è domenica, 7/12 è lunedì. Con i vecchi blocchi "dal giorno 1"
    // (martedì 1/12) entrambi cadevano nella prima settimana. Con la
    // settimana del calendario la domenica chiude la prima e il lunedì apre
    // la seconda.
    final r = await ripartizione(
      DateTime(2026, 12, 1),
      [
        app(DateTime(2026, 12, 6, 9), StatoCalendario.concordato),
        app(DateTime(2026, 12, 7, 9), StatoCalendario.concordato),
      ],
    );
    expect(r.settimane, [1, 1, 0, 0, 0]);
  });

  test('una visita il 5/12 cade nella settimana lunedì 30/11', () async {
    final r = await ripartizione(
      DateTime(2026, 12, 1),
      [app(DateTime(2026, 12, 5, 9), StatoCalendario.concordato)],
    );
    expect(r.descrizione, '1 visita nel mese, settimanali 1+0+0+0+0');
  });
}
