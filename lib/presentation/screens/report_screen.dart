import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/presentation/providers/report_provider.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';
import 'package:informatoreMS20/presentation/widgets/report_charts.dart';

/// Report delle visite effettuate.
///
/// Tutti i numeri vengono da [reportProvider]: solo gli appuntamenti `fatto`
/// degli ultimi 12 mesi di calendario (mese corrente compreso). La prima
/// scheda è il riepilogo, poi il grafico a barre per mese, la torta per
/// distretto, la classifica dei primi 10 medici e il confronto fra gli ultimi
/// 4 anni solari — quest'ultimo mostra sempre tutte e quattro le colonne,
/// anche quando un anno è a zero.
class ReportScreen extends ConsumerWidget {
  const ReportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final datiAsync = ref.watch(reportProvider);

    return Scaffold(
      appBar: AppBar(title: const TitoloPagina('Report'), centerTitle: true),
      body: datiAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Errore: $err', textAlign: TextAlign.center),
          ),
        ),
        data: (dati) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Riepilogo(dati: dati),
                    const SizedBox(height: 14),
                    _Scheda(
                      titolo: 'Visite per mese',
                      sottotitolo:
                          '${dati.inizio.formatItalia()} – ${dati.fine.formatItalia()}'
                          ' · ${dati.totale} visite',
                      child: _BarreMesi(dati: dati),
                    ),
                    const SizedBox(height: 14),
                    _Scheda(
                      titolo: 'Visite per distretto',
                      sottotitolo: 'Quote sul totale delle visite del periodo',
                      child: TortaDistretti(
                        distretti: dati.distretti,
                        totale: dati.totale,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _Scheda(
                      titolo: 'Primi 10 medici',
                      sottotitolo:
                          'Dal più visitato · percentuale sul totale di '
                          '${dati.totale} visite',
                      child: _TabellaMedici(dati: dati),
                    ),
                    const SizedBox(height: 14),
                    _Scheda(
                      titolo: 'Visite per anno',
                      sottotitolo: 'Ultimi 4 anni solari, dal più vecchio',
                      child: _BarreAnni(dati: dati),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Riepilogo ───────────────────────────────────────────────────────────────

class _Riepilogo extends StatelessWidget {
  const _Riepilogo({required this.dati});

  final ReportDati dati;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Intestazione compatta: titolo e intervallo sulla stessa riga.
          Row(
            children: [
              Icon(
                Icons.insights_rounded,
                size: 16,
                color: cs.onPrimaryContainer,
              ),
              const SizedBox(width: 6),
              Text(
                'VISITE EFFETTUATE',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: cs.onPrimaryContainer,
                ),
              ),
              const Spacer(),
              Text(
                '${dati.inizio.formatItalia()} – ${dati.fine.formatItalia()}',
                style: TextStyle(
                  fontSize: 10,
                  color: cs.onPrimaryContainer.withValues(alpha: 0.65),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // I tre numeri stanno sulla stessa riga: la scheda resta bassa e
          // dice subito totale e ritmo medio.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Statistica(
                  etichetta: 'Visite 12 mesi',
                  valore: '${dati.totale}',
                  chiaveValore: const Key('report-totale'),
                  dimensione: 24,
                ),
              ),
              Expanded(
                child: _Statistica(
                  etichetta: 'Media mensile',
                  valore: formattaDecimale(dati.mediaMensile),
                ),
              ),
              Expanded(
                child: _Statistica(
                  etichetta: 'Media settimanale',
                  valore: formattaDecimale(dati.mediaSettimanale),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Statistica extends StatelessWidget {
  const _Statistica({
    required this.etichetta,
    required this.valore,
    this.chiaveValore,
    this.dimensione = 17,
  });

  final String etichetta;
  final String valore;

  /// Chiave sul numero (i test la usano per leggere il valore).
  final Key? chiaveValore;

  final double dimensione;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          etichetta,
          maxLines: 2,
          style: TextStyle(
            fontSize: 11,
            height: 1.15,
            color: cs.onPrimaryContainer.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          valore,
          key: chiaveValore,
          style: TextStyle(
            fontSize: dimensione,
            fontWeight: FontWeight.w700,
            height: 1.1,
            color: cs.onPrimaryContainer,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

// ─── Schede ──────────────────────────────────────────────────────────────────

class _Scheda extends StatelessWidget {
  const _Scheda({
    required this.titolo,
    required this.sottotitolo,
    required this.child,
  });

  final String titolo;
  final String sottotitolo;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              titolo,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sottotitolo,
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

// ─── Grafici ─────────────────────────────────────────────────────────────────

class _BarreMesi extends StatelessWidget {
  const _BarreMesi({required this.dati});

  final ReportDati dati;

  @override
  Widget build(BuildContext context) {
    final massimo = dati.mesi.fold<int>(
      0,
      (m, mese) => mese.visite > m ? mese.visite : m,
    );

    return GraficoBarre(
      altezza: 170,
      dati: [
        for (final mese in dati.mesi)
          BarraDato(
            valore: '${mese.visite}',
            etichetta: mesiBrevi[mese.mese - 1],
            sottotitolo: (mese.mese == 1 || mese == dati.mesi.first)
                ? '${mese.anno}'
                : null,
            frazione: massimo == 0 ? 0 : mese.visite / massimo,
            tooltip:
                '${mesiBrevi[mese.mese - 1]} ${mese.anno}: '
                '${mese.visite} ${mese.visite == 1 ? 'visita' : 'visite'}',
            chiave: Key('report-mese-${mese.anno}-${mese.mese}'),
          ),
      ],
    );
  }
}

class _BarreAnni extends StatelessWidget {
  const _BarreAnni({required this.dati});

  final ReportDati dati;

  @override
  Widget build(BuildContext context) {
    final massimo = dati.anni.fold<int>(
      0,
      (m, anno) => anno.visite > m ? anno.visite : m,
    );

    return GraficoBarre(
      altezza: 140,
      dati: [
        for (final anno in dati.anni)
          BarraDato(
            valore: '${anno.visite}',
            etichetta: '${anno.anno}',
            frazione: massimo == 0 ? 0 : anno.visite / massimo,
            tooltip:
                'Anno ${anno.anno}: ${anno.visite} '
                '${anno.visite == 1 ? 'visita' : 'visite'}',
            chiave: Key('report-anno-${anno.anno}'),
          ),
      ],
    );
  }
}

// ─── Classifica medici ───────────────────────────────────────────────────────

class _TabellaMedici extends StatelessWidget {
  const _TabellaMedici({required this.dati});

  final ReportDati dati;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final stileIntestazione = TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.4,
      color: cs.onSurfaceVariant,
    );

    if (dati.primiMedici.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Nessuna visita effettuata negli ultimi 12 mesi.',
          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              SizedBox(width: 24, child: Text('#', style: stileIntestazione)),
              Expanded(child: Text('MEDICO', style: stileIntestazione)),
              SizedBox(
                width: 52,
                child: Text(
                  'VISITE',
                  textAlign: TextAlign.end,
                  style: stileIntestazione,
                ),
              ),
              SizedBox(
                width: 58,
                child: Text(
                  '%',
                  textAlign: TextAlign.end,
                  style: stileIntestazione,
                ),
              ),
            ],
          ),
        ),
        for (var i = 0; i < dati.primiMedici.length; i++)
          _RigaMedico(
            posizione: i + 1,
            medico: dati.primiMedici[i],
            ultima: i == dati.primiMedici.length - 1,
          ),
      ],
    );
  }
}

class _RigaMedico extends StatelessWidget {
  const _RigaMedico({
    required this.posizione,
    required this.medico,
    required this.ultima,
  });

  final int posizione;
  final MedicoVisite medico;
  final bool ultima;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: Key('report-medico-$posizione'),
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        border: ultima
            ? null
            : Border(
                bottom: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.6),
                  width: 0.5,
                ),
              ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '$posizione',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            child: Text(
              medico.nome,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: cs.onSurface),
            ),
          ),
          SizedBox(
            width: 52,
            child: Text(
              '${medico.visite}',
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: cs.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          SizedBox(
            width: 58,
            child: Text(
              formattaPercentuale(medico.quota),
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                color: cs.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
