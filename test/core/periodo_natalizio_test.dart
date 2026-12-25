import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/date/periodo_natalizio.dart';

/// L'addobbo della Home compare dal 21 dicembre al 6 gennaio, estremi inclusi.
/// Il periodo attraversa il cambio d'anno: è il caso che si sbaglia più
/// facilmente confrontando due date invece di mese e giorno.
void main() {
  group('inPeriodoNatalizio', () {
    test('parte il 21 dicembre, non il 20', () {
      expect(inPeriodoNatalizio(DateTime(2026, 12, 20, 23, 59)), isFalse);
      expect(inPeriodoNatalizio(DateTime(2026, 12, 21)), isTrue);
    });

    test('finisce il 6 gennaio, non il 7', () {
      expect(inPeriodoNatalizio(DateTime(2027, 1, 6, 23, 59)), isTrue);
      expect(inPeriodoNatalizio(DateTime(2027, 1, 7)), isFalse);
    });

    test('attraversa il cambio d\'anno', () {
      expect(inPeriodoNatalizio(DateTime(2026, 12, 31)), isTrue);
      expect(inPeriodoNatalizio(DateTime(2027, 1, 1)), isTrue);
    });

    test('tutti gli altri giorni restano fuori', () {
      expect(inPeriodoNatalizio(DateTime(2026, 11, 30)), isFalse);
      expect(inPeriodoNatalizio(DateTime(2026, 6, 25)), isFalse);
      expect(inPeriodoNatalizio(DateTime(2026, 1, 10)), isFalse);
    });
  });
}
