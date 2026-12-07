import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';
import 'package:informatoreMS20/presentation/widgets/appuntamento_riga.dart';

/// La card resta compatta (e senza overflow) con il pulsante filtro anche su
/// uno schermo stretto da telefono.
void main() {
  testWidgets('con il pulsante filtro la card resta sotto i 96px a 360px',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AppuntamentoRigaCompatta(
            app: CalendarioAppuntamento(
              id: 'a1',
              medicoId: 'm1',
              data: DateTime(2026, 12, 9, 9, 30),
              stato: StatoCalendario.proposto,
              fasciaOrariaId: 'f1',
            ),
            medico: const Medico(
              id: 'm1',
              nome: 'Dott. Alessandro Bianchi',
              specializzazioneId: 's1',
              periodicitaGiorni: 30,
              telefono: '3331234567',
            ),
            specializzazione: const Specializzazione(
              id: 's1',
              nome: 'Cardiologia',
              icona: Icons.favorite,
            ),
            fascia: const FasciaOraria(
              id: 'f1',
              idMedico: 'm1',
              nr: 0,
              minutiInizio: 540,
              minutiFine: 720,
              distrettoId: 7,
              zonaId: 'z1',
              indirizzo: 'Via Guglielmo Marconi 128',
            ),
            distretto: const Distretto(
              codice: 7,
              nrDistretto: 7,
              nome: 'Milano Centro Storico',
              codiceAsl: 1,
            ),
            azioneFiltro: IconButton(
              icon: const Icon(Icons.filter_alt_outlined, size: 18),
              constraints: const BoxConstraints(),
              padding: const EdgeInsets.all(4),
              onPressed: () {},
            ),
            onTap: () {},
          ),
        ),
      ),
    );

    final box = tester.getSize(find.byType(Card));
    expect(box.height, lessThan(96),
        reason: 'il pulsante filtro non deve gonfiare la card');
  });
}
