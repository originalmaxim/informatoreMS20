import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/presentation/widgets/icona_natale.dart';

/// L'addobbo natalizio della Home: c'è solo dal 21/12 al 6/01, al centro della
/// AppBar, e fuori dal periodo non deve né comparire né occupare spazio.
void main() {
  Future<void> pumpIcona(WidgetTester tester, DateTime data) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            centerTitle: true,
            title: IconaNatalizia(data: data),
          ),
        ),
      ),
    );
  }

  testWidgets('nel periodo natalizio è visibile al centro della AppBar',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final data in [
      DateTime(2026, 12, 21),
      DateTime(2026, 12, 25),
      DateTime(2027, 1, 1),
      DateTime(2027, 1, 6),
    ]) {
      await pumpIcona(tester, data);

      // Lascia completare il caricamento dell'SVG: un file rotto deve far
      // fallire il test, non passare in silenzio.
      await tester.pumpAndSettle();

      final icona = find.byType(SvgPicture);
      expect(icona, findsOneWidget, reason: '$data deve essere nel periodo');
      expect(tester.takeException(), isNull);
      expect(
        tester.getCenter(icona).dx,
        closeTo(400 / 2, 1),
        reason: 'l\'addobbo sta al centro in alto',
      );
    }
  });

  testWidgets('fuori dal periodo non compare e non occupa spazio',
      (tester) async {
    for (final data in [
      DateTime(2026, 12, 20),
      DateTime(2027, 1, 7),
      DateTime(2026, 7, 15),
    ]) {
      await pumpIcona(tester, data);
      expect(find.byType(SvgPicture), findsNothing, reason: '$data fuori periodo');
      expect(tester.getSize(find.byType(IconaNatalizia)), Size.zero);
    }
  });
}
