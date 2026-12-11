import 'package:flutter_test/flutter_test.dart';

import 'package:informatoreMS20/core/models/medico.dart';

/// La colonna `medici.email` viaggia nel JSON con lo stesso nome: un errore di
/// battitura qui farebbe fallire l'upsert con "column ... does not exist".
void main() {
  test('email sopravvive al giro toJson/fromJson', () {
    const medico = Medico(
      id: 'm1',
      nome: 'Rossi',
      specializzazioneId: 's1',
      periodicitaGiorni: 30,
      email: 'rossi@example.it',
    );

    final json = medico.toJson();
    expect(json['email'], 'rossi@example.it');
    expect(Medico.fromJson(json).email, 'rossi@example.it');
  });

  test('senza email il campo resta null', () {
    const medico = Medico(
      id: 'm1',
      nome: 'Rossi',
      specializzazioneId: 's1',
      periodicitaGiorni: 30,
    );

    expect(medico.toJson()['email'], isNull);
    expect(Medico.fromJson(medico.toJson()).email, isNull);
    expect(Medico.fromJson({'id': 'm1'}).email, isNull);
  });

  test('copyWith(email: null) svuota il campo', () {
    const medico = Medico(
      id: 'm1',
      nome: 'Rossi',
      specializzazioneId: 's1',
      periodicitaGiorni: 30,
      email: 'rossi@example.it',
    );

    expect(medico.copyWith(email: null).email, isNull);
    expect(medico.copyWith().email, 'rossi@example.it');
    expect(
      medico.copyWith(email: 'nuova@example.it').email,
      'nuova@example.it',
    );
  });
}
