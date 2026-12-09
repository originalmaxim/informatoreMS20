import 'package:flutter/material.dart';
import 'package:informatoreMS20/presentation/widgets/app_bar_titolo.dart';

/// Schermata Report (placeholder)
class ReportScreen extends StatelessWidget {
  const ReportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const TitoloPagina('Report'),
        centerTitle: true,
      ),
      body: Center(
        child: Text(
          'Report - In sviluppo',
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
    );
  }
}
