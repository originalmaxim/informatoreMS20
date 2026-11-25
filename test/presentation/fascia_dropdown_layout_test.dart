import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regressione: le voci del menu "Fascia oraria" sono su DUE righe
/// (orario + struttura/indirizzo). Il `DropdownButtonFormField` impone di
/// default un'altezza fissa per voce che dentro il menu viene compressa a
/// 24px: le due righe traboccano di ~20px.
///
/// La correzione è `itemHeight: null`, che lascia a ogni voce la propria
/// altezza naturale. Qui si riproduce il widget usato dalle schermate nelle
/// due configurazioni.
Widget _menu({required bool correzione}) {
  final voci = [
    ('f1', '09:00 – 12:00 (principale)',
        'Poliambulatorio Centrale — Via Roma 1, Milano'),
    ('f2', '15:00 – 18:00', 'Studio privato — Via Verdi 4, Bergamo'),
  ];

  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 420,
          child: DropdownButtonFormField<String>(
            initialValue: 'f1',
            isExpanded: true,
            // Correzione: altezza libera nel menu e una sola riga nel campo.
            itemHeight: correzione ? null : kMinInteractiveDimension,
            selectedItemBuilder: correzione
                ? (context) => voci
                    .map((v) => Align(
                          alignment: Alignment.centerLeft,
                          child: Text(v.$2,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ))
                    .toList()
                : null,
            decoration: const InputDecoration(
              labelText: 'Fascia oraria *',
              border: OutlineInputBorder(),
            ),
            items: voci
                .map((v) => DropdownMenuItem<String>(
                      value: v.$1,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(v.$2,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis),
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(v.$3,
                                style: const TextStyle(fontSize: 12),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ))
                .toList(),
            onChanged: (_) {},
          ),
        ),
      ),
    ),
  );
}

Future<void> _apriMenu(WidgetTester tester) async {
  await tester.tap(find.byType(DropdownButtonFormField<String>));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('con la correzione il menu a due righe non trabocca',
      (tester) async {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_menu(correzione: true));
    await _apriMenu(tester);

    expect(find.textContaining('Poliambulatorio Centrale'), findsWidgets);
    expect(tester.takeException(), isNull,
        reason: "overflow anche con la correzione applicata");
  });

  testWidgets('con altezza fissa il difetto si riproduce (controllo)',
      (tester) async {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_menu(correzione: false));
    await _apriMenu(tester);

    // Se il difetto non si riproduce più, la correzione non serve più: il
    // test fallisce e va rivisto, non ignorato.
    expect(tester.takeException(), isNotNull,
        reason: 'atteso overflow con altezza fissa: il pattern è cambiato');
  });
}