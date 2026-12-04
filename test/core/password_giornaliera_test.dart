import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/auth/password_giornaliera.dart';

/// La password di accesso è calcolata dalla data: giorno della settimana (3
/// lettere) `@` mese (3 lettere) `@` anno `!`. La regola esatta è l'unica cosa
/// che conta qui, quindi va inchiodata con l'esempio da cui è nata.
void main() {
  group('passwordDelGiorno', () {
    test('il 4 dicembre 2026 (venerdì) vale ven@dic@2026!', () {
      // 4 dicembre 2026 è un venerdì: è l'esempio da cui è nato il formato.
      expect(passwordDelGiorno(DateTime(2026, 12, 4)), 'ven@dic@2026!');
    });

    test('cambia con il giorno della settimana', () {
      // 5 dicembre 2026 è un sabato: cambia solo il primo blocco.
      expect(passwordDelGiorno(DateTime(2026, 12, 5)), 'sab@dic@2026!');
      // 7 dicembre 2026 è un lunedì.
      expect(passwordDelGiorno(DateTime(2026, 12, 7)), 'lun@dic@2026!');
    });

    test('cambia con il mese, anche a parità di giorno della settimana', () {
      // 30 novembre 2026 è un lunedì: stesso giorno della settimana del
      // 7 dicembre, ma mese diverso.
      expect(passwordDelGiorno(DateTime(2026, 11, 30)), 'lun@nov@2026!');
    });

    test('copre tutti i mesi con la sigla giusta', () {
      const attese = [
        'gen', 'feb', 'mar', 'apr', 'mag', 'giu',
        'lug', 'ago', 'set', 'ott', 'nov', 'dic',
      ];
      for (var mese = 1; mese <= 12; mese++) {
        final password = passwordDelGiorno(DateTime(2026, mese, 1));
        expect(
          password,
          endsWith('@${attese[mese - 1]}@2026!'),
          reason: 'mese $mese',
        );
      }
    });

    test('l\'anno è quello della data, non una costante', () {
      expect(passwordDelGiorno(DateTime(2027, 12, 4)), 'sab@dic@2027!');
      expect(passwordDelGiorno(DateTime(2025, 12, 4)), 'gio@dic@2025!');
    });

    test('il giorno del mese non entra nella password', () {
      // 4 e 11 dicembre 2026 sono entrambi venerdì: stessa password.
      expect(
        passwordDelGiorno(DateTime(2026, 12, 4)),
        passwordDelGiorno(DateTime(2026, 12, 11)),
      );
    });
  });

  group('passwordValida', () {
    final oggi = DateTime(2026, 12, 4);

    test('accetta la password di oggi', () {
      expect(passwordValida('ven@dic@2026!', adesso: oggi), isTrue);
    });

    test('ignora spazi ai bordi e maiuscole', () {
      expect(passwordValida('  ven@dic@2026!  ', adesso: oggi), isTrue);
      expect(passwordValida('VEN@DIC@2026!', adesso: oggi), isTrue);
      expect(passwordValida('Ven@Dic@2026!', adesso: oggi), isTrue);
    });

    test('rifiuta quella di ieri', () {
      // Il 3 dicembre 2026 è un giovedì: la password di ieri non vale oggi.
      expect(passwordValida('gio@dic@2026!', adesso: oggi), isFalse);
    });

    test('rifiuta se manca il punto esclamativo finale', () {
      expect(passwordValida('ven@dic@2026', adesso: oggi), isFalse);
    });

    test('rifiuta il giorno della settimana sbagliato', () {
      expect(passwordValida('sab@dic@2026!', adesso: oggi), isFalse);
    });

    test('rifiuta il mese sbagliato', () {
      expect(passwordValida('ven@nov@2026!', adesso: oggi), isFalse);
    });

    test('rifiuta l\'anno sbagliato', () {
      expect(passwordValida('ven@dic@2025!', adesso: oggi), isFalse);
    });

    test('rifiuta il separatore sbagliato', () {
      expect(passwordValida('ven-dic-2026!', adesso: oggi), isFalse);
      expect(passwordValida('ven+dic+2026!', adesso: oggi), isFalse);
    });

    test('rifiuta stringhe vuote e parziali', () {
      expect(passwordValida('', adesso: oggi), isFalse);
      expect(passwordValida('ven', adesso: oggi), isFalse);
      expect(passwordValida('ven@dic', adesso: oggi), isFalse);
      expect(passwordValida('@dic@2026!', adesso: oggi), isFalse);
    });
  });
}
