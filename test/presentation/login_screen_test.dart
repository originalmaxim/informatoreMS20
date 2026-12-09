import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/auth/password_giornaliera.dart';
import 'package:informatoreMS20/presentation/screens/login_screen.dart';

/// Il gate della password calcolata: con la password di oggi si entra (e solo
/// allora parte l'accesso al backend), con una sbagliata no.
void main() {
  /// Il campo Password è l'ultimo TextField: sopra c'è quello Utente.
  Finder campoPassword() => find.byType(TextField).last;

  Widget build({required Future<void> Function(dynamic ref) accedi}) {
    return ProviderScope(
      child: MaterialApp(
        home: LoginScreen(accedi: (ref) => accedi(ref)),
      ),
    );
  }

  testWidgets('la password di oggi fa partire l\'accesso', (tester) async {
    var chiamato = 0;

    await tester.pumpWidget(build(accedi: (_) async => chiamato++));
    await tester.pumpAndSettle();

    // La regola di calcolo non deve comparire a schermo.
    expect(find.text(passwordDelGiorno(DateTime.now())), findsNothing);
    expect(find.text('Password'), findsOneWidget);
    // Il campo utente c'è, precompilato con l'utente fisso e finto.
    expect(find.text('Utente'), findsOneWidget);
    expect(find.text('franco.savarese@libero.it'), findsOneWidget);

    await tester.enterText(
      campoPassword(),
      passwordDelGiorno(DateTime.now()),
    );
    await tester.tap(find.text('Accedi'));
    await tester.pumpAndSettle();

    expect(chiamato, 1);
  });

  testWidgets('una password sbagliata non fa partire nulla', (tester) async {
    var chiamato = 0;

    await tester.pumpWidget(build(accedi: (_) async => chiamato++));
    await tester.pumpAndSettle();

    await tester.enterText(campoPassword(), 'password-sbagliata');
    await tester.tap(find.text('Accedi'));
    await tester.pumpAndSettle();

    expect(chiamato, 0,
        reason: 'il controllo è locale e precede qualunque chiamata di rete');
    expect(find.text('Password non valida.'), findsOneWidget);
  });

  testWidgets('l\'errore si spegne quando si ricomincia a scrivere',
      (tester) async {
    await tester.pumpWidget(build(accedi: (_) async {}));
    await tester.pumpAndSettle();

    await tester.enterText(campoPassword(), 'sbagliata');
    await tester.tap(find.text('Accedi'));
    await tester.pumpAndSettle();
    expect(find.text('Password non valida.'), findsOneWidget);

    await tester.enterText(
      campoPassword(),
      passwordDelGiorno(DateTime.now()),
    );
    await tester.pump();
    expect(find.text('Password non valida.'), findsNothing);
  });

  testWidgets('l\'occhio mostra e ricopre la password', (tester) async {
    await tester.pumpWidget(build(accedi: (_) async {}));
    await tester.pumpAndSettle();

    bool oscurata() =>
        tester.widget<TextField>(campoPassword()).obscureText;

    // Di partenza è coperta, con l'occhio (non barrato) a disposizione.
    expect(oscurata(), isTrue);
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);

    // Un tap la scopre...
    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pumpAndSettle();
    expect(oscurata(), isFalse);
    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);

    // ...e un altro la ricopre.
    await tester.tap(find.byIcon(Icons.visibility_off_outlined));
    await tester.pumpAndSettle();
    expect(oscurata(), isTrue);
  });
}
