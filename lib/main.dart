import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/providers/supabase_provider.dart';
import 'package:informatoreMS20/presentation/providers/auth_provider.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';
import 'package:informatoreMS20/presentation/screens/home_screen.dart';
import 'package:informatoreMS20/presentation/screens/login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Future.delayed(const Duration(milliseconds: 1)); // Per permettere l'inizializzazione
  runApp(const ProviderScope(child: MyApp()));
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
          title: 'informatoreMS20',
          debugShowCheckedModeBanner: false,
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