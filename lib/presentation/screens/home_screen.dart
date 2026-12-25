import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:informatoreMS20/data/providers/local_store_provider.dart';
import 'package:informatoreMS20/presentation/providers/auth_provider.dart';
import 'package:informatoreMS20/presentation/providers/sync_provider.dart';
import 'package:informatoreMS20/presentation/screens/dashboard_screen.dart';
import 'package:informatoreMS20/presentation/screens/operazioni_pendenti_screen.dart';
import 'package:informatoreMS20/presentation/screens/prossimi_appuntamenti_screen.dart';
import 'package:informatoreMS20/presentation/screens/report_screen.dart';
import 'package:informatoreMS20/presentation/screens/zone_screen.dart';
import 'package:informatoreMS20/presentation/screens/specializzazioni_screen.dart';
import 'package:informatoreMS20/presentation/screens/medici_list_screen.dart';
import 'package:informatoreMS20/presentation/screens/appuntamenti_concordati_screen.dart';
import 'package:informatoreMS20/presentation/screens/calendario_mese_screen.dart';
import 'package:informatoreMS20/presentation/screens/asl_screen.dart';
import 'package:informatoreMS20/presentation/screens/distretti_screen.dart';
import 'package:informatoreMS20/presentation/screens/aree_screen.dart';
import 'package:informatoreMS20/presentation/screens/periodi_non_lavorativi_screen.dart';
import 'package:informatoreMS20/presentation/screens/prodotti_screen.dart';
import 'package:informatoreMS20/presentation/screens/storico_full_screen.dart';
import 'package:informatoreMS20/presentation/widgets/icona_natale.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        // Niente titolo: il marchio sta già grande nell'intestazione della
        // dashboard, sotto la barra. Ripeterlo qui lo mostrava due volte.
        // Al centro, solo nel periodo 21/12–6/01, compare l'addobbo natalizio;
        // fuori stagione il widget è vuoto e non sposta nulla.
        centerTitle: true,
        title: const IconaNatalizia(),
        actions: const [SincronizzaButton(), SizedBox(width: 8)],
      ),
      drawer: const AppDrawer(),
      body: const Column(
        children: [
          SyncStatusBanner(),
          Expanded(child: DashboardScreen()),
        ],
      ),
      bottomNavigationBar: const BottomNavBar(),
    );
  }
}

/// Versione con lo stamp dell'ultima modifica (`2.0.mmgghhmm`, es.
/// `2.0.12061146`), mostrata nel drawer sotto il marchio.
///
/// REGOLA: ogni volta che si porta una modifica al programma va aggiornato
/// [versioneApp] con mese, giorno, ora e minuti del momento. Il valore non si
/// calcola a runtime: è scritto qui, così resta la data della build in cui la
/// modifica è entrata.
const String versioneApp = '2.0.12251009';

/// Marchio AQUAVIS completo (riga "AQUAVIS" + sottotitolo), con le
/// proporzioni del file: si adatta alla larghezza disponibile.
class MarchioCompleto extends StatelessWidget {
  const MarchioCompleto({super.key, this.maxWidth = 320});

  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: AspectRatio(
        // 1190.6 × 251.4 è il viewBox del file.
        aspectRatio: 1190.6 / 251.4,
        child: SvgPicture.asset(
          'assets/logo/aquavis.svg',
          fit: BoxFit.contain,
          semanticsLabel: 'AQUAVIS Dermoidraceutica',
        ),
      ),
    );
  }
}

/// Pulsante "Sincronizza" nella AppBar della Home.
///
/// È la via d'uscita quando le modifiche fatte da un altro dispositivo non
/// sono arrivate: il realtime di Supabase non recupera gli eventi persi
/// mentre l'app era in background o offline, quindi serve una rilettura a
/// richiesta. Mentre legge, l'icona gira e il tap è disabilitato.
class SincronizzaButton extends ConsumerStatefulWidget {
  const SincronizzaButton({super.key});

  @override
  ConsumerState<SincronizzaButton> createState() => _SincronizzaButtonState();
}

class _SincronizzaButtonState extends ConsumerState<SincronizzaButton> {
  bool _inCorso = false;

  Future<void> _sincronizza() async {
    if (_inCorso) return;
    setState(() => _inCorso = true);
    try {
      final esito = await ref.read(sincronizzaOraProvider)();
      if (!mounted) return;
      final (messaggio, colore) = switch (esito) {
        EsitoManuale.completata => ('Sincronizzato', null),
        EsitoManuale.inAttesa => (
            'Letture aggiornate, ma restano operazioni in coda: '
                'verranno inviate al ritorno della rete.',
            null,
          ),
        EsitoManuale.fallitaOffline => (
            'Nessuna connessione: stai vedendo gli ultimi dati disponibili.',
            null,
          ),
        EsitoManuale.fallita => (
            'Sincronizzazione non riuscita: controlla la connessione '
                'o riprova.',
            Theme.of(context).colorScheme.error,
          ),
      };
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(messaggio), backgroundColor: colore),
        );
    } finally {
      // Solo dopo lo snackbar: in caso di eccezione inattesa lo stato non
      // deve restare "in corso" a bloccare il pulsante.
      if (mounted) setState(() => _inCorso = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: _inCorso ? 'Sincronizzazione in corso…' : 'Sincronizza',
      onPressed: _inCorso ? null : _sincronizza,
      icon: _inCorso
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            )
          : const Icon(Icons.sync_rounded),
    );
  }
}

/// Banner di stato: offline, operazioni in attesa, operazioni fallite.
///
/// Non è un `MaterialBanner`: un widget in cima al body, così non sposta il
/// layout e si aggiorna senza azioni di dismiss.
class SyncStatusBanner extends ConsumerWidget {
  const SyncStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connection = ref.watch(connectionStatusProvider);
    final cs = Theme.of(context).colorScheme;

    // Riproduce la UI quando cambia uno dei valori osservati.
    return ListenableBuilder(
      listenable: connection,
      builder: (context, _) {
        final offline = connection.offline;
        final pending = connection.pendingCount;
        final failed = connection.failedCount;

        String? message;
        Color? background;
        Color? foreground;
        VoidCallback? onTap;

        if (failed > 0) {
          message = failed == 1
              ? '1 operazione non sincronizzata. Tocca per rivederla.'
              : '$failed operazioni non sincronizzate. Tocca per rivederle.';
          background = cs.errorContainer;
          foreground = cs.onErrorContainer;
          onTap = () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const OperazioniPendentiScreen(),
            ),
          );
        } else if (offline && pending > 0) {
          message = 'Offline: $pending ${pending == 1 ? 'operazione' : 'operazioni'} '
              'in attesa. Verranno inviate al ritorno della rete.';
          background = cs.tertiaryContainer;
          foreground = cs.onTertiaryContainer;
        } else if (pending > 0) {
          message = '$pending ${pending == 1 ? 'operazione' : 'operazioni'} '
              'in attesa di sincronizzazione.';
          background = cs.secondaryContainer;
          foreground = cs.onSecondaryContainer;
        } else if (offline) {
          message = 'Offline: stai vedendo gli ultimi dati disponibili.';
          background = cs.surfaceContainerHighest;
          foreground = cs.onSurfaceVariant;
        }

        if (message == null) return const SizedBox.shrink();

        return Material(
          color: background,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    failed > 0 ? Icons.error_outline : Icons.cloud_off_outlined,
                    size: 18,
                    color: foreground,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      message,
                      style: TextStyle(fontSize: 13, color: foreground),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class BottomNavBar extends ConsumerWidget {
  const BottomNavBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return NavigationBar(
      onDestinationSelected: (index) {
        switch (index) {
          case 0:
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ProssimiAppuntamentiScreen()),
            );
            break;
          case 1:
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AppuntamentiConcordatiScreen()),
            );
            break;
          case 2:
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CalendarioMeseScreen()),
            );
            break;
          // Il quarto tasto è lo Storico (non il Calendario: era un `case 3`
          // copiato, e il tasto apriva di nuovo il calendario).
          case 3:
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const StoricoFullScreen()),
            );
            break;
          case 4:
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ReportScreen()),
            );
            break;
        }
      },
      selectedIndex: 0,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.table_chart_outlined),
          label: 'Pianifica',
        ),
        NavigationDestination(
          icon: Icon(Icons.book_outlined),
          label: 'Gestisci',
        ),
        NavigationDestination(
          icon: Icon(Icons.calendar_today),
          label: 'Calendario',
        ),
        // Dopo il Calendario: lo storico è la lettura all'indietro dello stesso
        // calendario.
        NavigationDestination(
          icon: Icon(Icons.history_rounded),
          label: 'Storico',
        ),
        NavigationDestination(
          icon: Icon(Icons.bar_chart_outlined),
          label: 'Report',
        ),
      ],
    );
  }
}

class AppDrawer extends ConsumerWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Drawer(
      width: 300,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Header con gradiente ────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [cs.primary, cs.primary.withValues(alpha: 0.75)],
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: cs.onPrimary.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: cs.onPrimary.withValues(alpha: 0.3),
                        width: 2,
                      ),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: SvgPicture.asset(
                      'assets/logo/aquavis_gocce.svg',
                      colorFilter: ColorFilter.mode(
                        cs.onPrimary,
                        BlendMode.srcIn,
                      ),
                      semanticsLabel: 'AQUAVIS',
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Stesso titolo della Home: il marchio (lettere +
                        // gocce) e sotto la versione, come nell'AppBar.
                        SvgPicture.asset(
                          'assets/logo/aquavis_titolo.svg',
                          height: 24,
                          colorFilter: ColorFilter.mode(
                            cs.onPrimary,
                            BlendMode.srcIn,
                          ),
                          semanticsLabel: 'AQUAVIS',
                        ),
                        const SizedBox(height: 4),
                        Text(
                          versioneApp,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onPrimary.withValues(alpha: 0.8),
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ── Corpo con sezioni scrollabile ──────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionLabel('Principale'),
                    _DrawerItem(
                      icon: Icons.table_chart_outlined,
                      label: 'Pianifica',
                      onTap: () => _openScreen(context, const ProssimiAppuntamentiScreen()),
                    ),
                    _DrawerItem(
                      icon: Icons.handshake_outlined,
                      label: 'Gestisci',
                      onTap: () => _openScreen(context, const AppuntamentiConcordatiScreen()),
                    ),
                    _DrawerItem(
                      icon: Icons.calendar_month_rounded,
                      label: 'Calendario',
                      onTap: () => _openScreen(context, const CalendarioMeseScreen()),
                    ),
                    _DrawerItem(
                      icon: Icons.history_rounded,
                      label: 'Storico appuntamenti',
                      onTap: () => _openScreen(context, const StoricoFullScreen()),
                    ),
                    _DrawerItem(
                      icon: Icons.bar_chart_rounded,
                      label: 'Report',
                      onTap: () => _openScreen(context, const ReportScreen()),
                    ),

                    const SizedBox(height: 12),
                    const _SectionLabel('Catalogo'),
                    _DrawerItem(
                      icon: Icons.inventory_2_outlined,
                      label: 'Prodotti',
                      onTap: () => _openScreen(context, const ProdottiScreen()),
                    ),

                    const SizedBox(height: 12),
                    const _SectionLabel('Anagrafica'),
                    _DrawerItem(
                      icon: Icons.location_on_outlined,
                      label: 'Zone',
                      onTap: () => _openScreen(context, const ZoneScreen()),
                    ),
                    _DrawerItem(
                      icon: Icons.category_outlined,
                      label: 'Specializzazioni',
                      onTap: () => _openScreen(context, const SpecializzazioniScreen()),
                    ),
                    _DrawerItem(
                      icon: Icons.medical_services_outlined,
                      label: 'Medici',
                      onTap: () => _openScreen(context, const MediciListScreen()),
                    ),
                    _DrawerItem(
                      icon: Icons.account_balance_outlined,
                      label: 'ASL',
                      onTap: () => _openScreen(context, const AslScreen()),
                    ),
                    _DrawerItem(
                      icon: Icons.map_outlined,
                      label: 'Distretti',
                      onTap: () => _openScreen(context, const DistrettiScreen()),
                    ),
                    _DrawerItem(
                      icon: Icons.grid_on_outlined,
                      label: 'Aree',
                      onTap: () => _openScreen(context, const AreeScreen()),
                    ),

                    const SizedBox(height: 12),
                    const _SectionLabel('Pianificazione'),
                    _DrawerItem(
                      icon: Icons.event_busy_rounded,
                      label: 'Periodi non lavorativi',
                      onTap: () => _openScreen(
                          context, const PeriodiNonLavorativiScreen()),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),

            // ── Footer: Logout isolato ──────────────────────────────────────
            const Divider(height: 1),
            _DrawerItem(
              icon: Icons.logout_rounded,
              label: 'Logout',
              destructive: true,
              onTap: () async {
                Navigator.pop(context);
                await _logoutConAvviso(context, ref);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _openScreen(BuildContext context, Widget screen) {
    Navigator.pop(context);
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  /// La coda appartiene all'utente: al logout va cancellata, ma prima si
  /// avvisa se ci sono operazioni non sincronizzate che andrebbero perse.
  Future<void> _logoutConAvviso(BuildContext context, WidgetRef ref) async {
    final local = ref.read(localStoreProvider);
    final pendenti = await local.pendingCount() + await local.failedCount();

    if (pendenti > 0) {
      if (!context.mounted) return;
      final conferma = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Operazioni non sincronizzate'),
          content: Text(
            '$pendenti ${pendenti == 1 ? 'operazione non sincronizzata andrà persa' : 'operazioni non sincronizzate andranno perse'} '
            'uscendo. Continuare?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annulla'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Esci'),
            ),
          ],
        ),
      );
      if (conferma != true) return;
    }

    await local.clearMutations();
    if (!context.mounted) return;
    await ref.read(authProvider.notifier).logout();
  }
}

/// Label di sezione (es. "PRINCIPALE", "ANAGRAFICA").
class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
      child: Text(
        text.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}

/// Singola voce del drawer con icona in box arrotondato colorato.
class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final Color bgColor = destructive
        ? cs.errorContainer
        : cs.primaryContainer;
    final Color fgColor = destructive
        ? cs.onErrorContainer
        : cs.onPrimaryContainer;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 22, color: fgColor),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: destructive ? cs.error : cs.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: cs.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
