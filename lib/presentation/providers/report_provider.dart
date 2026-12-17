import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/presentation/providers/calendario_provider.dart';
import 'package:informatoreMS20/presentation/providers/distretto_provider.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';
import 'package:informatoreMS20/presentation/providers/periodi_non_lavorativi_provider.dart'
    show periodiNonLavorativiProvider, calcolaGiorniNonLavorativi;

/// Quante colonne ha il grafico dei mesi: la finestra mobile del Report.
const int mesiReport = 12;

/// Quante righe mostra la classifica dei medici più visitati.
const int mediciInClassifica = 10;

/// Quanti anni solari mostra il grafico finale (anno corrente compreso).
const int anniReport = 4;

/// Visite effettuate in un mese della finestra di 12 mesi.
class VisiteMese {
  final int anno;
  final int mese; // 1..12
  final int visite;

  const VisiteMese({
    required this.anno,
    required this.mese,
    required this.visite,
  });
}

/// Visite effettuate in un distretto, con la quota sul totale del periodo.
class DistrettoVisite {
  final String nome;
  final int visite;
  final double quota; // 0..1

  const DistrettoVisite({
    required this.nome,
    required this.visite,
    required this.quota,
  });
}

/// Visite effettuate da un medico, con la quota sul totale del periodo.
class MedicoVisite {
  final String medicoId;
  final String nome;
  final int visite;
  final double quota; // 0..1

  const MedicoVisite({
    required this.medicoId,
    required this.nome,
    required this.visite,
    required this.quota,
  });
}

/// Visite effettuate in un anno solare.
class VisiteAnno {
  final int anno;
  final int visite;

  const VisiteAnno({required this.anno, required this.visite});
}

/// Tutti i numeri della schermata Report, calcolati in un colpo solo.
class ReportDati {
  /// Primo giorno del primo mese della finestra (12 mesi inclusi).
  final DateTime inizio;

  /// Ultimo giorno considerato: oggi. Le visite future non contano.
  final DateTime fine;

  /// Totale delle visite effettuate (`fatto`) nella finestra.
  final int totale;

  /// Dodici mesi, dal più vecchio al più recente.
  final List<VisiteMese> mesi;

  /// Distretti in ordine decrescente di visite (non filtrati: il widget
  /// raggruppa la coda in "Altri").
  final List<DistrettoVisite> distretti;

  /// Primi [mediciInClassifica] medici, dal più visitato.
  final List<MedicoVisite> primiMedici;

  /// Gli ultimi [anniReport] anni solari, sempre tutti presenti anche a zero.
  final List<VisiteAnno> anni;

  /// Quanti medici distinti hanno almeno una visita nel periodo.
  final int mediciConVisite;

  /// Mesi della finestra con almeno un giorno lavorativo. Agosto e i periodi
  /// non lavorativi configurati restano fuori: sono il divisore della media.
  final int mesiAttivi;

  /// Settimane (lunedì–domenica) della finestra con almeno un giorno
  /// lavorativo: stesso criterio di [mesiAttivi].
  final int settimaneAttive;

  const ReportDati({
    required this.inizio,
    required this.fine,
    required this.totale,
    required this.mesi,
    required this.distretti,
    required this.primiMedici,
    required this.anni,
    required this.mediciConVisite,
    required this.mesiAttivi,
    required this.settimaneAttive,
  });

  /// Media delle visite per mese **lavorativo**: agosto e i periodi di stop
  /// non entrano nel divisore (le visite restano nel totale).
  double get mediaMensile => mesiAttivi == 0 ? 0 : totale / mesiAttivi;

  /// Media delle visite per settimana lavorativa, con lo stesso criterio.
  double get mediaSettimanale =>
      settimaneAttive == 0 ? 0 : totale / settimaneAttive;

  /// Il mese con più visite, oppure null se non ce n'è nessuna.
  VisiteMese? get meseDiPunta {
    VisiteMese? migliore;
    for (final m in mesi) {
      if (m.visite == 0) continue;
      if (migliore == null || m.visite > migliore.visite) migliore = m;
    }
    return migliore;
  }
}

/// Dati del Report.
///
/// Conta solo le visite **effettuate** (`stato == fatto`): gli annullati e gli
/// accordi ancora in corso (concordato/confermato) non sono visite. Il periodo
/// è una finestra di 12 **mesi di calendario** che finisce con il mese
/// corrente: le colonne del grafico sono mesi interi, non un intervallo che
/// parte a metà mese.
///
/// Il distretto si risolve dalla fascia dell'appuntamento
/// (`fasciaOrariaId`), come nello Storico; per le righe più vecchie che non
/// hanno la fascia si ripiega sulla fascia principale (nr = 0) del medico,
/// così nessuna visita resta fuori dalla torta per un campo mancante.
final reportProvider = FutureProvider.autoDispose<ReportDati>((ref) async {
  final calendario = await ref.watch(calendarioProvider.future);
  final medici = await ref.watch(mediciProvider.future);
  final fasce = await ref.watch(fasceOrarieProvider.future);
  final distretti = await ref.watch(distrettoProvider.future);
  final periodiStop = await ref.watch(periodiNonLavorativiProvider.future);

  final oggi = DateTime.now().dateOnly;
  // Mese corrente compreso: oggi 11/12/2026 → 01/01/2026 .. 11/12/2026.
  final inizio = DateTime(oggi.year, oggi.month - (mesiReport - 1), 1);

  final giorniStop = calcolaGiorniNonLavorativi(periodiStop);

  // Un giorno è lavorativo se non è di agosto e non cade in un periodo di
  // stop configurato. Agosto e i periodi di stop non entrano nel divisore
  // delle medie: un mese o una settimana contano solo se hanno almeno un
  // giorno lavorativo. Le visite restano invece tutte nel totale.
  bool giornoLavorativo(DateTime giorno) =>
      giorno.month != 8 &&
      !giorniStop.contains(DateTime(giorno.year, giorno.month, giorno.day));

  final mesiAttivi = <String>{};
  final settimaneAttive = <DateTime>{};
  for (var g = inizio;
      !g.isAfter(oggi);
      g = DateTime(g.year, g.month, g.day + 1)) {
    if (!giornoLavorativo(g)) continue;
    mesiAttivi.add('${g.year}-${g.month}');
    // Chiave della settimana: il suo lunedì.
    settimaneAttive.add(DateTime(g.year, g.month, g.day - (g.weekday - 1)));
  }

  final fasciaById = <String, FasciaOraria>{
    for (final f in fasce)
      if (f.id != null) f.id!: f,
  };
  final fasciaPrincipale = {
    for (final f in fasce)
      if (f.nr == 0) f.idMedico: f,
  };
  final distrettoByCodice = {for (final d in distretti) d.codice: d};
  final medicoById = {for (final m in medici) m.id: m};

  final perMese = List<int>.filled(mesiReport, 0);
  final perMedico = <String, int>{};
  final perDistretto = <String, int>{};

  // Gli anni ci sono sempre tutti, anche senza una sola visita: il grafico
  // deve mostrare la colonna 2023 (a zero) e non "saltarla".
  final primoAnno = oggi.year - (anniReport - 1);
  final perAnno = {
    for (var anno = primoAnno; anno <= oggi.year; anno++) anno: 0,
  };

  var totale = 0;

  String nomeDistretto(CalendarioAppuntamento a) {
    final fascia =
        (a.fasciaOrariaId != null ? fasciaById[a.fasciaOrariaId] : null) ??
        fasciaPrincipale[a.medicoId];
    if (fascia == null) return 'Senza distretto';
    final distretto = distrettoByCodice[fascia.distrettoId];
    final nome = distretto?.etichetta.trim() ?? '';
    return nome.isEmpty ? 'Senza distretto' : nome;
  }

  for (final a in calendario) {
    // Una visita annullata non è una visita; un accordo ancora in corso
    // nemmeno. Anche una riga "fatto" con data futura è un dato incoerente:
    // non entra nelle statistiche.
    if (a.stato != StatoCalendario.fatto) continue;
    final giorno = a.soloData;
    if (giorno.isAfter(oggi)) continue;

    final anno = perAnno[a.data.year];
    if (anno != null) perAnno[a.data.year] = anno + 1;

    // Fuori dalla finestra: conta solo nel grafico degli anni.
    if (giorno.isBefore(inizio)) continue;

    final indice =
        (giorno.year - inizio.year) * 12 + (giorno.month - inizio.month);
    if (indice < 0 || indice >= mesiReport) continue;

    perMese[indice]++;
    totale++;
    perMedico[a.medicoId] = (perMedico[a.medicoId] ?? 0) + 1;
    final distretto = nomeDistretto(a);
    perDistretto[distretto] = (perDistretto[distretto] ?? 0) + 1;
  }

  final mesi = <VisiteMese>[];
  for (var i = 0; i < mesiReport; i++) {
    final mese = DateTime(inizio.year, inizio.month + i, 1);
    mesi.add(VisiteMese(anno: mese.year, mese: mese.month, visite: perMese[i]));
  }

  double quota(int visite) => totale == 0 ? 0 : visite / totale;

  final distrettiOrdinati =
      [
        for (final voce in perDistretto.entries)
          DistrettoVisite(
            nome: voce.key,
            visite: voce.value,
            quota: quota(voce.value),
          ),
      ]..sort((a, b) {
        final confronto = b.visite.compareTo(a.visite);
        if (confronto != 0) return confronto;
        return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
      });

  final mediciOrdinati =
      [
        for (final voce in perMedico.entries)
          MedicoVisite(
            medicoId: voce.key,
            nome: () {
              final nome = medicoById[voce.key]?.nomeCompleto.trim() ?? '';
              return nome.isEmpty ? 'Medico sconosciuto' : nome;
            }(),
            visite: voce.value,
            quota: quota(voce.value),
          ),
      ]..sort((a, b) {
        final confronto = b.visite.compareTo(a.visite);
        if (confronto != 0) return confronto;
        return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
      });

  return ReportDati(
    inizio: inizio,
    fine: oggi,
    totale: totale,
    mesi: mesi,
    distretti: distrettiOrdinati,
    primiMedici: mediciOrdinati.take(mediciInClassifica).toList(),
    anni: [
      for (var anno = primoAnno; anno <= oggi.year; anno++)
        VisiteAnno(anno: anno, visite: perAnno[anno] ?? 0),
    ],
    mediciConVisite: perMedico.length,
    mesiAttivi: mesiAttivi.length,
    settimaneAttive: settimaneAttive.length,
  );
});
