import 'package:flutter/material.dart';
import 'package:informatoreMS20/core/extensions/date_time_extension.dart';
import 'package:informatoreMS20/core/extensions/specializzazione_extension.dart';
import 'package:informatoreMS20/core/models/calendario_appuntamento.dart';
import 'package:informatoreMS20/core/models/distretto.dart';
import 'package:informatoreMS20/core/models/fascia_oraria.dart';
import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/core/models/specializzazione.dart';

/// Riga compatta di un appuntamento, condivisa da "Pianifica" e "Gestisci".
///
/// Layout: blocco orario a sinistra, poi tre righe — nome del medico con il
/// chip dello stato e l'icona della specializzazione, indirizzo · distretto,
/// telefono.
///
/// Lo stato è indicato in due modi, sempre: il chip con l'etichetta accanto al
/// nome e il colore del bordo della card. Serve in entrambe le schermate — in
/// Pianifica l'intestazione del gruppo dice solo "Saltati" o il giorno, non se
/// l'appuntamento è proposto, confermato o concordato.
///
/// - [mostraData] accende la riga della data dentro il blocco orario. Serve in
///   Pianifica, dove le card del gruppo "Saltati" vengono da giorni diversi e
///   senza data sarebbero indistinguibili.
class AppuntamentoRigaCompatta extends StatelessWidget {
  const AppuntamentoRigaCompatta({
    super.key,
    required this.app,
    required this.medico,
    this.specializzazione,
    this.fascia,
    this.distretto,
    this.mostraData = false,
    this.azioneFiltro,
    required this.onTap,
    this.onDismiss,
  });

  final CalendarioAppuntamento app;
  final Medico? medico;
  final Specializzazione? specializzazione;
  final FasciaOraria? fascia;
  final Distretto? distretto;

  /// Riga della data (gg/mm) sopra l'orario nel blocco a sinistra.
  final bool mostraData;

  /// Pulsante-azione in basso a destra nella card (Pianifica: apre il filtro
  /// per distretto/zona/area partendo da questo medico).
  ///
  /// Sta dentro la card ma fuori dall'`InkWell` principale: toccare l'azione
  /// non deve aprire la finestra di dettaglio.
  final Widget? azioneFiltro;

  final VoidCallback onTap;

  /// Se valorizzato, la card si può scorrere verso sinistra per eliminare.
  ///
  /// Ritorna true solo se l'eliminazione è stata confermata: la card usa il
  /// valore per decidere se animare via la riga. Chi la implementa DEVE
  /// chiedere conferma prima di cancellare.
  final Future<bool> Function()? onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    // Colore dello stato: identifica a colpo d'occhio il tipo di appuntamento.
    // Per gli stati conclusi si passa al grigio, come faceva la card storica.
    final coloreStato = app.stato.isConcluso
        ? Colors.grey.shade400
        : app.stato.colore;

    final telefono = medico?.telefono?.trim();
    final hasTelefono = telefono != null && telefono.isNotEmpty;

    final indirizzo = fascia?.indirizzo?.trim();
    // Variabile locale: la promozione a non-null non funziona su un campo
    // pubblico della classe, solo su una variabile locale.
    final distrettoCorrente = distretto;

    // Sotto il nome una riga sola: indirizzo · distretto. La struttura è
    // volutamente omessa (l'indirizzo identifica già il luogo) per tenere la
    // card bassa.
    final rigaIndirizzo = [
      if (indirizzo != null && indirizzo.isNotEmpty) indirizzo,
      if (distrettoCorrente != null)
        'Distr. ${distrettoCorrente.campoDescrittivo}',
    ].join(' · ');

    final card = Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        // Bordo nel colore dello stato: è il colpo d'occhio sul tipo di
        // appuntamento (blu proposto, indaco confermato, verde acqua
        // concordato, grigio se concluso).
        side: BorderSide(color: coloreStato, width: 1.2),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            // Altezza dettata dal contenuto anche quando c'è un'azione a
            // destra: dentro una lista la Row sarebbe altrimenti tirata
            // all'altezza disponibile.
            mainAxisSize: MainAxisSize.min,
            children: [
              // Blocco orario (ed eventualmente data) a sinistra, tinto del
              // colore dello stato.
              Container(
                width: 56,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: coloreStato.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (mostraData)
                      Text(
                        app.soloData.formatGiornoMese(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: coloreStato,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                          height: 1.1,
                        ),
                      ),
                    Text(
                      app.oraFormattata,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: coloreStato,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            medico?.nomeCompleto ?? 'Medico sconosciuto',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        _ChipStato(stato: app.stato, colore: coloreStato),
                        // L'icona della specializzazione sta accanto al nome:
                        // il nome per esteso era una riga intera per
                        // un'informazione già data dall'icona.
                        if (specializzazione != null) ...[
                          const SizedBox(width: 6),
                          Tooltip(
                            message: specializzazione!.nome,
                            child: Icon(
                              specializzazione!.iconaSpecializzazione,
                              size: 17,
                              color: cs.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (rigaIndirizzo.isNotEmpty)
                      Row(
                        children: [
                          Icon(
                            Icons.place_rounded,
                            size: 12,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              rigaIndirizzo,
                              style: TextStyle(
                                color: cs.onSurfaceVariant,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    if (hasTelefono)
                      Row(
                        children: [
                          Icon(
                            Icons.phone_rounded,
                            size: 12,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              telefono,
                              style: TextStyle(
                                color: cs.onSurfaceVariant,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),

              // Azione in basso a destra: fila sulla stessa riga del contenuto
              // ma si allinea in basso, così resta un tocco separato dal
              // resto della card. `heightFactor: 1` evita che l'Align si
              // allarghi a tutta l'altezza disponibile (gonfierebbe la card).
              if (azioneFiltro != null)
                Align(
                  alignment: Alignment.bottomRight,
                  heightFactor: 1,
                  child: azioneFiltro,
                ),
            ],
          ),
        ),
      ),
    );

    final dismiss = onDismiss;
    if (dismiss == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
        child: card,
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 2),
      child: Dismissible(
        key: ValueKey('app-${app.id}'),
        direction: DismissDirection.endToStart,
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 24),
          margin: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: Colors.red.shade50,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(Icons.delete_rounded, color: Colors.red.shade700),
        ),
        confirmDismiss: (_) async {
          // La conferma vive nel chiamante: qui si aspetta la sua risposta e si
          // anima via la riga solo se la cancellazione è stata confermata.
          return dismiss();
        },
        child: card,
      ),
    );
  }
}

/// Chip compatto con l'etichetta dello stato dell'appuntamento.
class _ChipStato extends StatelessWidget {
  const _ChipStato({required this.stato, required this.colore});

  final StatoCalendario stato;

  /// Colore già risolto dal chiamante (grigio per gli stati conclusi).
  final Color colore;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colore.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        stato.label,
        style: TextStyle(
          color: colore,
          fontSize: 10,
          fontWeight: FontWeight.w600,
          height: 1.2,
        ),
      ),
    );
  }
}

/// Intestazione di un gruppo di appuntamenti nella lista.
///
/// [sottotitolo] distingue i gruppi "Saltati" (che raccolgono giorni diversi)
/// dalle intestazioni di giorno, dove la data è già nel titolo.
class IntestazioneGruppo extends StatelessWidget {
  const IntestazioneGruppo({
    super.key,
    required this.titolo,
    required this.count,
    this.sottotitolo,
    this.colore,
    this.icona,
  });

  final String titolo;
  final int count;
  final String? sottotitolo;
  final Color? colore;
  final IconData? icona;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = colore ?? cs.primary;

    return Container(
      // Header compatto: separa i gruppi senza rubare righe.
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 18,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          if (icona != null) ...[
            Icon(icona, size: 15, color: accent),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              titolo,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (sottotitolo != null) ...[
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                sottotitolo!,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 11),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
