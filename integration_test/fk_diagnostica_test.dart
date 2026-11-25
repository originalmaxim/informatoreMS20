import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:informatoreMS20/core/config/supabase_config.dart';

/// Diagnostica di sola lettura: verifica se i dati attuali permettono di
/// aggiungere foreign key RESTRICT senza violazioni.
///
///   flutter test integration_test\fk_diagnostica_test.dart -d windows \
///     --dart-define-from-file=env.json
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('diagnostica riferimenti per foreign key', (tester) async {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.apiKey,
    );
    final c = Supabase.instance.client;
    if (c.auth.currentSession == null) await c.auth.signInAnonymously();

    Future<List<Map<String, dynamic>>> tutte(String tabella) async {
      final rows = <Map<String, dynamic>>[];
      var from = 0;
      while (true) {
        final page = await c
            .from(tabella)
            .select()
            .order('${_pk(tabella)}', ascending: true)
            .range(from, from + 999);
        rows.addAll(page.map((r) => Map<String, dynamic>.from(r)));
        if (page.length < 1000) break;
        from += 1000;
      }
      return rows;
    }

    final asl = await tutte('asl');
    final distretti = await tutte('distretti');
    final zone = await tutte('zone');
    final aree = await tutte('aree');
    final specializzazioni = await tutte('specializzazioni');
    final medici = await tutte('medici');
    final fasce = await tutte('fasceOrarie');
    final calendario = await tutte('calendario_appuntamenti');

    final idAsl = asl.map((r) => r['codice']).toSet();
    final idDistretti = distretti.map((r) => r['codice']).toSet();
    final idZone = zone.map((r) => r['id']).toSet();
    final idAree = aree.map((r) => r['id']).toSet();
    final idSpec = specializzazioni.map((r) => r['id']).toSet();
    final idMedici = medici.map((r) => r['id']).toSet();
    final idFasce = fasce.map((r) => r['id']).toSet();

    int conta(List<Map<String, dynamic>> rows, bool Function(Map<String, dynamic>) test) =>
        rows.where(test).length;

    void report(String nome, int orfani, int vuoti) {
      debugPrint('FK $nome: orfani=$orfani stringa_vuota=$vuoti');
    }

    report(
      'distretti.codiceAsl -> asl',
      conta(distretti, (r) => r['codiceAsl'] != null && !idAsl.contains(r['codiceAsl'])),
      0,
    );
    report(
      'medici.specializzazioneId -> specializzazioni (NULL ammesso)',
      conta(medici, (r) {
        final v = r['specializzazioneId'];
        return v != null && !idSpec.contains(v);
      }),
      conta(medici, (r) => r['specializzazioneId'] == ''),
    );
    report(
      'fasce.idMedico -> medici',
      conta(fasce, (r) {
        final v = r['idMedico'];
        return v == null || v == '' || !idMedici.contains(v);
      }),
      conta(fasce, (r) => r['idMedico'] == ''),
    );
    report(
      'fasce.distrettoId -> distretti',
      conta(fasce, (r) => r['distrettoId'] != null && !idDistretti.contains(r['distrettoId'])),
      conta(fasce, (r) => r['distrettoId'] == 0),
    );
    report(
      'fasce.zonaId -> zone (NULL ammesso)',
      conta(fasce, (r) {
        final v = r['zonaId'];
        return v != null && v != '' && !idZone.contains(v);
      }),
      conta(fasce, (r) => r['zonaId'] == ''),
    );
    report(
      'fasce.idArea -> aree (NULL ammesso)',
      conta(fasce, (r) {
        final v = r['idArea'];
        return v != null && v != '' && !idAree.contains(v);
      }),
      conta(fasce, (r) => r['idArea'] == ''),
    );
    report(
      'calendario.medicoId -> medici',
      conta(calendario, (r) {
        final v = r['medicoId'];
        return v == null || v == '' || !idMedici.contains(v);
      }),
      0,
    );
    report(
      'calendario.fasciaOrariaId -> fasce (NULL ammesso)',
      conta(calendario, (r) {
        final v = r['fasciaOrariaId'];
        return v != null && v != '' && !idFasce.contains(v);
      }),
      conta(calendario, (r) => r['fasciaOrariaId'] == ''),
    );

    // Ciclo potenziale: medici.calendarioAppuntamentoId -> calendario
    final idApp = calendario.map((r) => r['id']).toSet();
    report(
      'medici.calendarioAppuntamentoId -> calendario (ciclo)',
      conta(medici, (r) {
        final v = r['calendarioAppuntamentoId'];
        return v != null && v != '' && !idApp.contains(v);
      }),
      conta(medici, (r) => r['calendarioAppuntamentoId'] == ''),
    );

    debugPrint('TOTALI: asl=${asl.length} distretti=${distretti.length} '
        'zone=${zone.length} aree=${aree.length} spec=${specializzazioni.length} '
        'medici=${medici.length} fasce=${fasce.length} calendario=${calendario.length}');
  }, timeout: const Timeout(Duration(minutes: 5)));
}

String _pk(String t) => switch (t) {
      'asl' || 'distretti' => 'codice',
      _ => 'id',
    };