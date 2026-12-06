import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:informatoreMS20/data/providers/local_store_provider.dart';
import 'package:informatoreMS20/data/remote/data_errors.dart';
import 'package:informatoreMS20/data/store/connection_status.dart';
import 'package:informatoreMS20/data/store/data_layer.dart';
import 'package:informatoreMS20/data/store/table_store.dart';
import 'package:informatoreMS20/data/sync/mutation_sync_service.dart';

import 'area_provider.dart';
import 'asl_provider.dart';
import 'calendario_provider.dart';
import 'distretto_provider.dart';
import 'medici_provider.dart';
import 'periodi_non_lavorativi_provider.dart';
import 'specializzazione_provider.dart';
import 'zone_provider.dart';

/// Stato di connessione / cache / coda, osservato dalla UI.
final connectionStatusProvider = Provider<ConnectionStatus>((ref) {
  final status = ConnectionStatus();
  ref.onDispose(status.dispose);
  return status;
});

/// Contatore comune incrementato a ogni rinfresco di qualunque tabella.
///
/// I provider derivati lo osservano così non serve ricordarsi di invalidare
/// ogni dipendenza a mano (es. `calendarioProvider` dipende da `mediciProvider`
/// e `fasceOrarieProvider` ma non si accorgerebbe di un cambiamento).
final datiVersionProvider = StateProvider<int>((ref) => 0);

/// Tabella → provider da invalidare dopo un flush riuscito.
///
/// L'invalidazione passa dal [ProviderContainer] e **non** dal `Ref` di
/// `dataLayerProvider`: quel provider è a monte di ogni provider dati (i
/// repository sono costruiti su `tableStoreProvider`, che osserva
/// `dataLayerProvider`), quindi `ref.invalidate(...)` dal suo element fa
/// scattare `CircularDependencyError` ("tried to invalidate a provider that
/// depends on me") in debug. Dal container si ottiene lo stesso effetto senza
/// quel vincolo, che qui sarebbe un falso positivo: si invalidano provider a
/// valle, mai un proprio antenato.
void invalidateTables(ProviderContainer container, Set<String> tabelle) {
  for (final t in tabelle) {
    switch (t) {
      case 'asl':
        container.invalidate(aslProvider);
      case 'distretti':
        container.invalidate(distrettoProvider);
      case 'zone':
        container.invalidate(zoneProvider);
      case 'aree':
        container.invalidate(areaProvider);
      case 'specializzazioni':
        container.invalidate(specializzazioneProvider);
      case 'medici':
        container.invalidate(mediciProvider);
      case 'fasceOrarie':
        container.invalidate(fasceOrarieProvider);
        container.invalidate(fasceOrarieMedicoProvider);
      case 'calendario_appuntamenti':
        container.invalidate(calendarioProvider);
      case 'periodi_non_lavorativi':
        container.invalidate(periodiNonLavorativiProvider);
    }
  }
  // `datiVersionProvider` è la rete di sicurezza: i provider che dipendono da
  // più tabelle lo osservano, quindi un cambiamento li rigenera anche se la
  // mappa sopra dimentica una dipendenza.
  container.read(datiVersionProvider.notifier).update((v) => v + 1);
}

/// Esito di una sincronizzazione manuale (pulsante "Sincronizza").
enum EsitoManuale {
  /// Lettura riuscita e coda vuota.
  completata,

  /// Lettura riuscita, ma restano scritture in coda (rete lenta o assente).
  inAttesa,

  /// Lettura fallita senza rete: la vista resta sulla cache.
  fallitaOffline,

  /// Lettura fallita per un errore non di rete (permessi, schema...).
  fallita,
}

/// Rinfresco manuale, quello dietro il pulsante "Sincronizza" della Home.
///
/// Non è un job periodico: è la via d'uscita quando le modifiche fatte da un
/// altro dispositivo non sono arrivate. Il realtime di Supabase consegna solo
/// gli eventi *mentre* il socket è aperto: quelli persi in background non
/// tornano mai, quindi serve una rilettura a richiesta. Il refetch usa
/// [TableStore.getAllRows], cioè la stessa lettura verificata del resto
/// dell'app (cache aggiornata, coda riapplicata sopra).
final sincronizzaOraProvider = Provider<Future<EsitoManuale> Function()>((ref) {
  return () async {
    final layer = ref.read(dataLayerProvider);
    final sync = ref.read(mutationSyncProvider);
    final connection = ref.read(connectionStatusProvider);

    // Tap dell'utente = tentativo di tornare online: si azzera lo stato
    // offline, così le letture che riescono lo riportano a online e quelle
    // che usano la cache lo segnalano tramite `setTableFromCache`.
    connection.setOffline(false);

    // 1) Prima le scritture locali: è quello che ci si aspetta da
    //    "Sincronizza", e il flush rinfresca già le tabelle toccate.
    await sync.flush();

    // 2) Poi la lettura verificata di tutte le tabelle. Su web non c'è la
    //    coda, ma il refetch resta l'unico catch-up possibile.
    final rinfrescate = <String>{};
    EsitoManuale esito = EsitoManuale.completata;
    for (final entry in layer.stores.entries) {
      try {
        await entry.value.getAllRows();
        rinfrescate.add(entry.key);
      } on NetworkFailure {
        // Una tabella non raggiungibile non ferma le altre: ognuna ha la
        // propria cache e il proprio stato.
        esito = EsitoManuale.fallitaOffline;
      } on DataException {
        esito = EsitoManuale.fallita;
      }
    }

    if (rinfrescate.isNotEmpty) {
      invalidateTables(ref.container, rinfrescate);
    }

    // `getAllRows` non solleva quando riesce a usare la cache: senza questo
    // controllo il pulsante direbbe "Sincronizzato" pur essendo offline.
    if (esito == EsitoManuale.completata &&
        (connection.offline || connection.usingCache)) {
      esito = EsitoManuale.fallitaOffline;
    }

    // Il flush può aver lasciato in coda ciò che non è partito: è "in
    // attesa", non un errore.
    if (esito == EsitoManuale.completata) {
      final local = ref.read(localStoreProvider);
      if (await local.pendingCount() > 0) return EsitoManuale.inAttesa;
    }
    return esito;
  };
});

/// Il layer dati condiviso (store per tabella, sync, realtime).
final dataLayerProvider = Provider<DataLayer>((ref) {
  final local = ref.watch(localStoreProvider);
  final connection = ref.watch(connectionStatusProvider);

  final layer = DataLayer(
    local: local,
    connection: connection,
    // `container` invece di `ref`: vedi `invalidateTables`.
    onTablesChanged: (tabelle) => invalidateTables(ref.container, tabelle),
  );
  ref.onDispose(layer.dispose);
  return layer;
});

/// `TableStore` di una tabella.
final tableStoreProvider = Provider.family<TableStore, String>((ref, table) {
  final layer = ref.watch(dataLayerProvider);
  final store = layer.stores[table];
  if (store == null) {
    throw StateError('Nessun TableStore per la tabella "$table".');
  }
  return store;
});

/// Il servizio di flush della coda.
final mutationSyncProvider = Provider<MutationSyncService>((ref) {
  return ref.watch(dataLayerProvider).sync;
});

/// Avvia i trigger di sincronizzazione. Va istanziato una volta, dal main.
final syncStarterProvider = Provider<SyncStarter>((ref) {
  final starter = SyncStarter(ref);
  ref.onDispose(starter.dispose);
  starter.start();
  return starter;
});

/// Trigger del flush:
/// 1. ritorno della rete (`connectivity_plus`);
/// 2. ritorno in foreground (`WidgetsBindingObserver`);
/// 3. timer di sicurezza ogni 60 s se la coda non è vuota;
/// 4. realtime per le modifiche degli altri dispositivi.
///
/// Il trigger 3 esiste perché `connectivity_plus` dice se esiste
/// un'interfaccia di rete attiva, non se c'è internet.
class SyncStarter with WidgetsBindingObserver {
  SyncStarter(this._ref);

  final Ref _ref;

  static const Duration _safetyInterval = Duration(seconds: 60);

  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _safetyTimer;
  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;

    _ref.read(dataLayerProvider).startRealtime();

    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
      final connected = results.any((r) => r != ConnectivityResult.none);
      if (connected) {
        _ref.read(mutationSyncProvider).flush();
      } else {
        _ref.read(connectionStatusProvider).setOffline(true);
      }
    });

    WidgetsBinding.instance.addObserver(this);

    _safetyTimer = Timer.periodic(_safetyInterval, (_) async {
      final local = _ref.read(localStoreProvider);
      if (await local.pendingCount() > 0) {
        _ref.read(mutationSyncProvider).flush();
      }
    });

    // Riavvio dell'app: la coda è su disco, si riprende subito.
    _ref.read(mutationSyncProvider).flush();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _ref.read(mutationSyncProvider).flush();
    }
  }

  void dispose() {
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _safetyTimer?.cancel();
    _safetyTimer = null;
    WidgetsBinding.instance.removeObserver(this);
  }
}