import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_riga.dart';

/// La riga condivisa con lo swipe: la card si anima via **solo** se il
/// chiamante conferma la cancellazione. Il chiamante (Gestisci) chiede conferma
/// dentro `onDismiss`; qui si verifica il contratto del widget.
void main() {
  final medico = Medico(
    id: 'm1',
    nome: 'Dott. Luca Verdi',
    specializzazioneId: 's1',
    periodicitaGiorni: 30,
  );

  final fascia = FasciaOraria(
    id: 'f1',
    idMedico: 'm1',
    nr: 0,
    minutiInizio: 9 * 60,
    minutiFine: 12 * 60,
    distrettoId: 7,
    zonaId: 'z1',
  );

  final app = CalendarioAppuntamento(
    id: 'a1',
    medicoId: 'm1',
    data: DateTime(2026, 12, 4, 9, 30),
    stato: StatoCalendario.concordato,
    fasciaOrariaId: 'f1',
  );

  Widget build({required Future<bool> Function()? onDismiss}) {
    return MaterialApp(
      home: Scaffold(
        body: AppuntamentoRigaCompatta(
          app: app,
          medico: medico,
          fascia: fascia,
          onTap: () {},
          onDismiss: onDismiss,
        ),
      ),
    );
  }

  Future<void> swipe(WidgetTester tester) async {
    await tester.drag(find.byType(Card), const Offset(-400, 0));
    await tester.pumpAndSettle();
  }

  testWidgets('con conferma true la card si anima via', (tester) async {
    var chiamate = 0;

    await tester.pumpWidget(build(onDismiss: () async {
      chiamate++;
      return true;
    }));
    await swipe(tester);

    expect(chiamate, 1, reason: 'la conferma deve essere richiesta');
    expect(find.byType(Card), findsNothing,
        reason: 'confermata: la riga esce dalla lista');
  });

  testWidgets('con conferma false la card resta', (tester) async {
    var chiamate = 0;

    await tester.pumpWidget(build(onDismiss: () async {
      chiamate++;
      return false;
    }));
    await swipe(tester);

    expect(chiamate, 1);
    expect(find.byType(Card), findsOneWidget,
        reason: 'non confermata: la riga torna al suo posto');
  });

  testWidgets('senza onDismiss lo swipe non è disponibile', (tester) async {
    await tester.pumpWidget(build(onDismiss: null));
    await swipe(tester);

    // Nessun Dismissible: la card non si sposta e non si perde nulla.
    expect(find.byType(Dismissible), findsNothing);
    expect(find.byType(Card), findsOneWidget);
  });
}
