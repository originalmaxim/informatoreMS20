import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:informatoreMS20/presentation/providers/report_provider.dart';

/// Abbreviazioni dei mesi, scritte in app (come nel Calendario) invece che via
/// `intl`: così non serve caricare i dati di locale per formattare un grafico.
const List<String> mesiBrevi = [
  'gen',
  'feb',
  'mar',
  'apr',
  'mag',
  'giu',
  'lug',
  'ago',
  'set',
  'ott',
  'nov',
  'dic',
];

/// Una colonna di un grafico a barre.
class BarraDato {
  const BarraDato({
    required this.valore,
    required this.etichetta,
    required this.frazione,
    required this.tooltip,
    this.sottotitolo,
    this.chiave,
  });

  /// Numero scritto sopra la colonna.
  final String valore;

  /// Etichetta sotto la colonna (mese o anno).
  final String etichetta;

  /// Riga piccola opzionale sotto l'etichetta (l'anno sotto il primo mese,
  /// sotto gennaio; la colonna resta alta uguale in tutte le colonne).
  final String? sottotitolo;

  /// Altezza della colonna, 0..1 rispetto alla colonna più alta.
  final double frazione;

  /// Testo del tooltip: il valore completo che la colonna non scrive.
  final String tooltip;

  final Key? chiave;
}

/// Grafico a barre verticali, senza dipendenze esterne.
///
/// Le colonne hanno un tetto di 24px (il resto dello slot resta aria), base
/// squadrata e cima arrotondata di 4px. Il valore sta sulla cima: con 12 mesi
/// o 4 anni il grafico resta leggibile senza tooltip, che comunque c'è per chi
/// tocca la colonna.
class GraficoBarre extends StatelessWidget {
  const GraficoBarre({
    super.key,
    required this.dati,
    required this.altezza,
    this.colore,
  });

  final List<BarraDato> dati;
  final double altezza;
  final Color? colore;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (dati.isEmpty) return SizedBox(height: altezza);
    return SizedBox(
      height: altezza,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slot = constraints.maxWidth / dati.length;
          // Il tetto dei 24px serve a non avere blocchi larghi su schermo
          // grande; il minimo evita barre invisibili a 12 colonne su 360px.
          final larghezzaBarra = math.min(24.0, math.max(5.0, slot * 0.62));
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final dato in dati)
                Expanded(
                  child: _ColonnaBarra(
                    dato: dato,
                    larghezzaBarra: larghezzaBarra,
                    colore: colore ?? cs.primary,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ColonnaBarra extends StatelessWidget {
  const _ColonnaBarra({
    required this.dato,
    required this.larghezzaBarra,
    required this.colore,
  });

  final BarraDato dato;
  final double larghezzaBarra;
  final Color colore;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final stileValore = TextStyle(
      fontSize: 9.5,
      fontWeight: FontWeight.w700,
      color: cs.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final stileEtichetta = TextStyle(fontSize: 9, color: cs.onSurfaceVariant);

    return Tooltip(
      message: dato.tooltip,
      child: Semantics(
        label: dato.tooltip,
        child: Column(
          key: dato.chiave,
          children: [
            // Altezze fisse per i testi: così la base delle barre è la stessa
            // in tutte le colonne, anche quando solo una ha il sottotitolo.
            SizedBox(
              height: 13,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(dato.valore, maxLines: 1, style: stileValore),
                ),
              ),
            ),
            const SizedBox(height: 3),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final altezzaBarra =
                      constraints.maxHeight * dato.frazione.clamp(0.0, 1.0);
                  // Una barra non nulla non deve sparire accanto a un picco
                  // molto più alto (1 contro 99): minimo 2px, la linea di base
                  // non basta a dire che quel mese ha una visita.
                  final altezzaVisibile = dato.frazione > 0
                      ? math.max(altezzaBarra, 2.0)
                      : 0.0;
                  return Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: larghezzaBarra,
                      height: altezzaVisibile,
                      decoration: BoxDecoration(
                        color: colore,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            // Base: una linea sottile e continua, non un bordo alle barre.
            Container(
              height: 1,
              color: cs.outlineVariant.withValues(alpha: 0.8),
            ),
            const SizedBox(height: 4),
            SizedBox(
              height: 11,
              child: Center(
                child: Text(dato.etichetta, maxLines: 1, style: stileEtichetta),
              ),
            ),
            SizedBox(
              height: 10,
              child: Center(
                child: Text(
                  dato.sottotitolo ?? '',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 8,
                    color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Grafico a torte (ciambella) dei distretti.
///
/// Oltre 6 fette diventano illeggibili: i primi 5 distretti restano distinti e
/// la coda confluisce in "Altri", con la legenda che riporta comunque visite e
/// percentuale. La legenda è il canale d'identità (nome accanto al colore), non
/// il colore da solo.
class TortaDistretti extends StatelessWidget {
  const TortaDistretti({
    super.key,
    required this.distretti,
    required this.totale,
  });

  final List<DistrettoVisite> distretti;
  final int totale;

  /// Ordine fisso dei colori delle fette (palette categorica validata).
  static const List<Color> _palette = [
    Color(0xFF257DE0),
    Color(0xFFF47230),
    Color(0xFF00B894),
    Color(0xFFF2A600),
    Color(0xFFEE7FAC),
    Color(0xFF008A17),
  ];

  List<_Fetta> _fette(ColorScheme cs) {
    if (distretti.length <= 6) {
      return [
        for (var i = 0; i < distretti.length; i++)
          _Fetta(
            nome: distretti[i].nome,
            visite: distretti[i].visite,
            colore: _palette[i],
          ),
      ];
    }
    final prime = [
      for (var i = 0; i < 5; i++)
        _Fetta(
          nome: distretti[i].nome,
          visite: distretti[i].visite,
          colore: _palette[i],
        ),
    ];
    final altri = distretti.skip(5).toList();
    prime.add(
      _Fetta(
        nome: 'Altri ${altri.length} distretti',
        visite: altri.fold(0, (somma, d) => somma + d.visite),
        colore: cs.outline,
      ),
    );
    return prime;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fette = _fette(cs);
    final donut = SizedBox(
      width: 190,
      height: 190,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size.square(190),
            painter: _TortaPainter(
              valori: [for (final f in fette) f.visite.toDouble()],
              colori: [for (final f in fette) f.colore],
              traccia: cs.surfaceContainerHighest,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$totale',
                key: const Key('report-torta-totale'),
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  height: 1,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                totale == 1 ? 'visita' : 'visite',
                style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );

    final legenda = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fette.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Nessuna visita nel periodo.',
              style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
            ),
          )
        else
          for (var i = 0; i < fette.length; i++)
            Padding(
              key: Key('report-distretto-$i'),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: fette[i].colore,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      fette[i].nome,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: cs.onSurface),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${fette[i].visite}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: cs.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  SizedBox(
                    width: 52,
                    child: Text(
                      formattaPercentuale(
                        totale == 0 ? 0 : fette[i].visite / totale,
                      ),
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: cs.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 430) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              donut,
              const SizedBox(width: 24),
              Expanded(child: legenda),
            ],
          );
        }
        return Column(children: [donut, const SizedBox(height: 14), legenda]);
      },
    );
  }
}

/// Percentuale in forma italiana, con un decimale: "23,4%".
String formattaPercentuale(double quota) {
  return '${(quota * 100).toStringAsFixed(1).replaceAll('.', ',')}%';
}

/// Numero con un decimale e la virgola: "10,3".
String formattaDecimale(double valore) {
  return valore.toStringAsFixed(1).replaceAll('.', ',');
}

class _Fetta {
  final String nome;
  final int visite;
  final Color colore;

  const _Fetta({
    required this.nome,
    required this.visite,
    required this.colore,
  });
}

class _TortaPainter extends CustomPainter {
  _TortaPainter({
    required this.valori,
    required this.colori,
    required this.traccia,
  });

  final List<double> valori;
  final List<Color> colori;
  final Color traccia;

  @override
  void paint(Canvas canvas, Size size) {
    final centro = Offset(size.width / 2, size.height / 2);
    const spessore = 26.0;
    final raggio = math.min(size.width, size.height) / 2 - spessore / 2 - 2;
    if (raggio <= 0) return;
    final rettangolo = Rect.fromCircle(center: centro, radius: raggio);

    // Traccia di fondo: si vede quando non ci sono visite o negli spazi.
    canvas.drawArc(
      rettangolo,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = spessore
        ..color = traccia,
    );

    final totale = valori.fold<double>(0, (somma, v) => somma + v);
    if (totale <= 0) return;

    // 2px di superficie tra le fette: lo spazio separa, non un bordo.
    final angoloSpazio = 2.0 / raggio;
    var inizio = -math.pi / 2;
    for (var i = 0; i < valori.length; i++) {
      final ampiezza = math.pi * 2 * valori[i] / totale;
      if (ampiezza <= angoloSpazio * 1.2) {
        inizio += ampiezza;
        continue;
      }
      canvas.drawArc(
        rettangolo,
        inizio + angoloSpazio / 2,
        ampiezza - angoloSpazio,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = spessore
          ..strokeCap = StrokeCap.butt
          ..color = colori[i],
      );
      inizio += ampiezza;
    }
  }

  @override
  bool shouldRepaint(_TortaPainter oldDelegate) {
    return oldDelegate.valori != valori ||
        oldDelegate.colori != colori ||
        oldDelegate.traccia != traccia;
  }
}
