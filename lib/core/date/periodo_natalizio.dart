/// Il periodo natalizio va dal **21 dicembre al 6 gennaio**, estremi inclusi.
///
/// Attraversa il cambio d'anno: si guardano solo mese e giorno, quindi il
/// 21/12/2026 e il 6/1/2027 sono entrambi dentro senza confrontare gli anni.
bool inPeriodoNatalizio(DateTime data) =>
    (data.month == 12 && data.day >= 21) ||
    (data.month == 1 && data.day <= 6);
