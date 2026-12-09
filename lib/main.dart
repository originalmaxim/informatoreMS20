// `kIsWeb` non è esportato da `material.dart`: va preso da `foundation.dart`
// (`widgets.dart` la esporta solo con `show Brightness, UniqueKey`).
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:informatoreMS20/core/providers/supabase_provider.dart';
import 'package:informatoreMS20/data/preferences/preferenze_store.dart';
import 'package:informatoreMS20/presentation/providers/auth_provider.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';
import 'package:informatoreMS20/presentation/screens/home_screen.dart';
import 'package:informatoreMS20/presentation/screens/login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();


  // Preferenze persistite (utente corrente, medici per giorno). Se
  // `SharedPreferences` non è disponibile si prosegue con lo store in memoria:
  // l'app funziona, le preferenze non sopravvivono al riavvio.
  PreferenzeStore preferenze = PreferenzeMemoria();
  try {
    preferenze = PreferenzeSharedPreferences(
      await SharedPreferences.getInstance(),
    );
  } catch (_) {
    // Nessun crash: si resta sul ripiego in memoria.
  }

  runApp(
    ProviderScope(
      overrides: [preferenzeStoreProvider.overrideWithValue(preferenze)],
      child: const MyApp(),
    ),
  );
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Aspetta l'inizializzazione Supabase
    final supabaseInit = ref.watch(supabaseInitializationProvider);

    return supabaseInit.when(
      data: (_) {
        final isAuthenticated = ref.watch(isAuthenticatedProvider);

        if (isAuthenticated) {
          // Avvia sync e realtime solo dopo l'autenticazione: senza sessione
          // le policy RLS non consentono né letture né scritture.
          ref.watch(syncStarterProvider);
        }

        return MaterialApp(
          // Titolo della scheda del browser su web e nome del task su Android:
          // deve coincidere col marchio, non col nome della cartella.
          title: 'AQUAVIS',
          debugShowCheckedModeBanner: false,
          // Tutta l'app in italiano: date picker, time picker, "Annulla",
          // intestazioni e nomi di mesi/giorni del TableCalendar.
          locale: const Locale('it', 'IT'),
          supportedLocales: const [Locale('it', 'IT')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          // Su web centra l'app in una colonna da telefono.
          builder: (context, child) => _materialAppBuilder(context, child!),
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF4ECDC4),
              brightness: Brightness.light,
            ),
            useMaterial3: true,
            cardTheme: CardThemeData(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            chipTheme: ChipThemeData(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),),
          ),
          home: isAuthenticated ? const HomeScreen() : const LoginScreen(),
        );
      },
      loading: () => const MaterialApp(
        home: Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      ),
      error: (err, stack) => MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                'Errore inizializzazione Supabase\n\n$err',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
/// `builder` di `MaterialApp`: su web centra l'app in una colonna da 960 px,
/// su mobile restituisce il figlio invariato.
///
/// Su web la finestra del browser è molto più larga di un telefono e l'app è
/// un layout da telefono: senza vincolo si stira su tutta la pagina. 960 px è
/// il doppio della colonna storica (480) e lascia aria ai lati sui monitor.
///
/// Il vincolo è un `maxWidth`, non una larghezza fissa: su un telefono (o su
/// una finestra più stretta di 960) è inerte, quindi l'app continua ad
/// adattarsi alla larghezza reale dello schermo. Non c'è nessun rilevamento di
/// dispositivo da mantenere: lo fa `ConstrainedBox` da solo. `builder`
/// avvolge il Navigator, quindi il vincolo vale per tutte le schermate
/// raggiunte con `Navigator.push`, non solo per la Home.
Widget _materialAppBuilder(BuildContext context, Widget child) {
  if (!kIsWeb) return child;
  return ColoredBox(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: child,
      ),
    ),
  );
}
