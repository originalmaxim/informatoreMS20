import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:informatoreMS20/core/auth/password_giornaliera.dart';
import 'package:informatoreMS20/presentation/providers/auth_provider.dart';
import 'package:informatoreMS20/presentation/providers/utente_provider.dart';

/// Schermata di accesso: una password, calcolata dalla data di oggi.
///
/// La regola di calcolo NON è mostrata qui (né altrove nell'app): chi ha il
/// file compilato la può leggere comunque, ma stamparla a schermo la
/// regalerebbe a chiunque apra l'app. La password si digita e basta.
///
/// Superato il controllo, l'accesso al backend resta quello di sempre (login
/// anonimo Supabase): questa schermata decide chi apre l'app, non cosa si può
/// fare sui dati — quello resta nelle policy RLS.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.accedi});

  /// Accesso effettivo al backend. Di default è `authProvider.login()`; il
  /// parametro esiste per poter provare la schermata senza toccare la rete.
  final Future<void> Function(WidgetRef ref)? accedi;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final TextEditingController _passwordCtrl = TextEditingController();

  /// Campo utente: non è un'autenticazione, è la chiave con cui si separano le
  /// preferenze (es. medici per giorno) tra utenti diversi. È un utente
  /// **finto e fisso** ([utentePredefinito]): parte sempre compilato con
  /// quello, anche se in passato era stato usato un altro nome.
  late final TextEditingController _utenteCtrl;

  bool _loading = false;

  /// true dopo un tentativo con password sbagliata: accende l'errore sotto il
  /// campo e si spegne alla prima modifica del testo.
  bool _passwordSbagliata = false;

  /// true = password coperta (pallini). L'occhio nel campo la scopre per
  /// controllare cosa si sta digitando.
  bool _oscura = true;

  @override
  void initState() {
    super.initState();
    // Utente fisso e finto: il campo parte sempre da [utentePredefinito], non
    // dall'ultimo nome salvato. Chi lo modifica lo vede comunque accettato —
    // è solo la chiave delle preferenze, non un'autenticazione.
    _utenteCtrl = TextEditingController(text: utentePredefinito);
  }

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _utenteCtrl.dispose();
    super.dispose();
  }

  Future<void> _doLogin() async {
    if (_loading) return;

    // Il controllo è locale e viene prima di qualunque chiamata di rete: chi
    // non ha la password di oggi non arriva a toccare il backend.
    if (!passwordValida(_passwordCtrl.text)) {
      setState(() => _passwordSbagliata = true);
      return;
    }

    // L'utente è la chiave delle preferenze: si memorizza prima dell'accesso,
    // così la Home le legge già per l'utente giusto.
    ref.read(utenteCorrenteProvider.notifier).imposta(_utenteCtrl.text);

    setState(() {
      _passwordSbagliata = false;
      _loading = true;
    });

    try {
      final accedi = widget.accedi;
      if (accedi != null) {
        await accedi(ref);
      } else {
        await ref.read(authProvider.notifier).login();
      }
    } on AuthException catch (e) {
      _showError(_authErrorMessage(e));
    } catch (e) {
      _showError('Errore di accesso: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
        duration: const Duration(seconds: 6),
      ),
    );
  }

  /// Traduce i codici di errore Supabase Auth in messaggi comprensibili.
  String _authErrorMessage(AuthException e) {
    switch (e.code) {
      case 'anonymous_provider_disabled':
        return 'Accesso anonimo non abilitato. Abilitalo nella dashboard Supabase → Authentication → Providers → Anonymous.';
      case 'invalid_credentials':
        return 'Credenziali non valide.';
      case 'over_request_rate_limit':
        return 'Troppi tentativi. Attendi qualche minuto.';
      case 'user_banned':
        return 'Utente disabilitato.';
      case 'network_error':
        return 'Errore di rete. Controlla la connessione e riprova.';
      default:
        return 'Errore di accesso (${e.code ?? 'sconosciuto'}): ${e.message}';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.medical_services,
                size: 80,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 24),
              Text(
                'InformatoreMS20',
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'Gestisci i tuoi appuntamenti medici',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
              ),
              const SizedBox(height: 40),
              // Campo utente: chiave delle preferenze, non un'autenticazione.
              // Fisso e finto di default ([utentePredefinito]), modificabile.
              TextField(
                controller: _utenteCtrl,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Utente',
                  prefixIcon: const Icon(Icons.person_outline_rounded),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _passwordCtrl,
                obscureText: _oscura,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.go,
                onSubmitted: (_) => _doLogin(),
                // L'errore si spegne appena si corregge: resta acceso solo
                // finché il campo non viene toccato.
                onChanged: (_) {
                  if (_passwordSbagliata) {
                    setState(() => _passwordSbagliata = false);
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    tooltip: _oscura ? 'Mostra password' : 'Nascondi password',
                    icon: Icon(
                      _oscura
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(() => _oscura = !_oscura),
                  ),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  border: const OutlineInputBorder(),
                  errorText:
                      _passwordSbagliata ? 'Password non valida.' : null,
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _loading ? null : _doLogin,
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _loading
                      ? const SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Accedi',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
