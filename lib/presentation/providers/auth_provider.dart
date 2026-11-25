import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Stato di autenticazione.
enum AuthStatus { unknown, authenticated, unauthenticated }

/// Provider per gestire lo stato di login con Supabase Auth.
///
/// Lo `StateNotifierProvider` chiama già `dispose()` del notifier alla sua
/// distruzione: non serve un `ref.onDispose` aggiuntivo (lo chiamerebbe due
/// volte e lancerebbe "Tried to use AuthNotifier after dispose").
final authProvider = StateNotifierProvider<AuthNotifier, AuthStatus>((ref) {
  return AuthNotifier();
});

class AuthNotifier extends StateNotifier<AuthStatus> {
  AuthNotifier()
      : super(_statusDaSessione(
          Supabase.instance.client.auth.currentSession,
        )) {
    // Al riavvio la sessione persistita viene ripristinata in modo
    // asincrono: ascoltare lo stream evita di mostrare il login a un utente
    // che è ancora autenticato.
    _sub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      state = _statusDaSessione(data.session);
    });
  }

  StreamSubscription<AuthState>? _sub;

  static AuthStatus _statusDaSessione(Session? session) =>
      session != null ? AuthStatus.authenticated : AuthStatus.unauthenticated;

  Future<void> login() async {
    // Login anonimo via Supabase Auth.
    // Eventuali errori (provider anonimo non abilitato, rete) vengono
    // propagati alla UI che li mostra all'utente.
    await Supabase.instance.client.auth.signInAnonymously();
    state = AuthStatus.authenticated;
  }

  Future<void> logout() async {
    // Tenta il sign-out. Se per qualsiasi motivo fallisce (es. già
    // disconnesso), lo stato locale viene comunque portato a
    // "unauthenticated" per riflettere ciò che l'utente vede.
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {
      // Ignora: lo stato locale viene aggiornato comunque.
    }
    state = AuthStatus.unauthenticated;
  }

  /// Login con email/password.
  Future<void> loginWithEmail(String email, String password) async {
    await Supabase.instance.client.auth
        .signInWithPassword(email: email, password: password);
    state = AuthStatus.authenticated;
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

/// Helper per controllare se l'utente è loggato.
final isAuthenticatedProvider = Provider<bool>((ref) {
  return ref.watch(authProvider) == AuthStatus.authenticated;
});