import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:informatoreMS20/core/date/periodo_natalizio.dart';

/// Addobbo natalizio della Home: due palline di Natale con le foglie
/// d'agrifoglio, al centro della AppBar.
///
/// Compare solo dal 21 dicembre al 6 gennaio (estremi inclusi); fuori dal
/// periodo non occupa spazio. [data] esiste per i test: senza, si usa oggi.
class IconaNatalizia extends StatelessWidget {
  const IconaNatalizia({super.key, this.data});

  final DateTime? data;

  @override
  Widget build(BuildContext context) {
    if (!inPeriodoNatalizio(data ?? DateTime.now())) {
      return const SizedBox.shrink();
    }
    return SvgPicture.asset(
      'assets/natale/palline_agrifoglio.svg',
      height: 40,
      semanticsLabel: 'Buon Natale',
    );
  }
}
