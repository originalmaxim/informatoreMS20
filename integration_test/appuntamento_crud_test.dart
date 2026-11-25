import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:informatoreMS20/core/config/supabase_config.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/data/local/sqlite_store.dart';
import 'package:informatoreMS20/data/repositories/remote/supabase_calendario_repository.dart';
import 'package:informatoreMS20/data/store/connection_status.dart';
import 'package:informatoreMS20/data/store/data_layer.dart';

/// Prova di scrittura reale: inserisce un appuntamento di test, verifica che
/// sia su Supabase con i campi coerenti, poi lo cancella e verifica che sparisca.
///
/// Ogni riga creata ha `note = 'TEST-CLAUDE-DELETE'` e viene rimossa sia dal
/// test sia, in ogni caso, nel tearDown (pulizia diretta via API).
///
///   flutter test integration_test\appuntamento_crud_test.dart -d windows \
///     --dart-define-from-file=env.json
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const marker = 'TEST-CLAUDE-DELETE';

  testWidgets('inserimento e cancellazione di un appuntamento', (tester) async {
    // `testWidgets` serve solo per il binding di integration_test: qui si usa
    // direttamente il layer dati, senza UI.
    expect(SupabaseConfig.isConfigured, isTrue);

    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.apiKey,
    );
    final client = Supabase.instance.client;
    if (client.auth.currentSession == null) {
      await client.auth.signInAnonymously();
    }
    expect(client.auth.currentSession, isNotNull);

    // Pulizia preventiva di eventuali residui di run precedenti.
    await client.from('calendario_appuntamenti').delete().eq('note', marker);

    // 1) Sceglie un medico con una fascia reale (nr=0, non cancellata).
    final fasce = await client
        .from('fasceOrarie')
        .select('id, "idMedico", nr, "isFittizia"')
        .eq('deleted', false)
        .eq('isFittizia', false)
        .order('nr')
        .limit(50);
    expect(fasce, isNotEmpty, reason: 'nessuna fascia utilizzabile');

    Map<String, dynamic>? fasciaScelta;
    String? medicoId;
    for (final f in fasce) {
      final idMedico = f['idMedico'] as String?;
      if (idMedico == null || idMedico.isEmpty) continue;
      final medici = await client
          .from('medici')
          .select('id')
          .eq('id', idMedico)
          .limit(1);
      if (medici.isNotEmpty) {
        fasciaScelta = Map<String, dynamic>.from(f);
        medicoId = idMedico;
        break;
      }
    }
    expect(fasciaScelta, isNotNull, reason: 'nessuna coppia medico+fascia valida');
    final fasciaId = fasciaScelta!['id'] as String;
    final nr = (fasciaScelta['nr'] as num).toInt();
    debugPrint('USO medico=$medicoId fascia=$fasciaId nr=$nr');

    // 2) Layer dati reale, cache su file temporaneo.
    final tempDir = await Directory.systemTemp.createTemp('informatore_crud_');
    final local = SqliteStore(
      factory: databaseFactoryFfi,
      path: '${tempDir.path}/cache.db',
    );
    final layer = DataLayer(
      local: local,
      connection: ConnectionStatus(),
      onTablesChanged: (_) {},
    );
    final repo = SupabaseCalendarioRepository(
      layer.stores['calendario_appuntamenti']!,
    );

    final id = 'test-${DateTime.now().microsecondsSinceEpoch}';
    final data = DateTime.now().add(const Duration(days: 3));

    try {
      // 3) Inserimento: passa dalla coda come una scrittura dell'app.
      final result = await repo.save(CalendarioAppuntamento(
        id: id,
        medicoId: medicoId!,
        data: data,
        stato: StatoCalendario.concordato,
        dataCreazione: DateTime.now(),
        fasciaOrariaId: fasciaId,
        fasciaNumero: nr,
        note: marker,
      ));
      debugPrint('SAVE: synced=${result.synced}');
      expect(result.synced, isTrue, reason: 'la scrittura è rimasta in coda');

      // 4) Verifica diretta su Supabase.
      final letto = await client
          .from('calendario_appuntamenti')
          .select()
          .eq('id', id)
          .limit(1);
      expect(letto, hasLength(1), reason: 'la riga non è su Supabase');
      final riga = Map<String, dynamic>.from(letto.first);
      expect(riga['medicoId'], medicoId);
      expect(riga['fasciaOrariaId'], fasciaId);
      expect((riga['fasciaNumero'] as num).toInt(), nr);
      expect(riga['note'], marker);
      debugPrint('VERIFICA DOPO INSERT: ${riga['id']} '
          'fascia=${riga['fasciaOrariaId']} nr=${riga['fasciaNumero']}');

      // 5) Deve comparire anche nella lettura dell'app (cache + coda applicata).
      final tutti = await repo.getAll();
      expect(tutti.where((a) => a.id == id), hasLength(1),
          reason: 'la riga non compare nella lettura dell\'app');

      // 6) Cancellazione.
      final del = await repo.delete(id);
      expect(del.synced, isTrue);

      final dopo = await client
          .from('calendario_appuntamenti')
          .select()
          .eq('id', id)
          .limit(1);
      expect(dopo, isEmpty, reason: 'la riga è ancora su Supabase');
      debugPrint('VERIFICA DOPO DELETE: riga rimossa');

      final tuttiDopo = await repo.getAll();
      expect(tuttiDopo.where((a) => a.id == id), isEmpty,
          reason: 'la riga compare ancora nella lettura dell\'app');
    } finally {
      // Pulizia garantita anche in caso di fallimento.
      await client.from('calendario_appuntamenti').delete().eq('note', marker);
      await client.from('calendario_appuntamenti').delete().eq('id', id);
      layer.dispose();
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}