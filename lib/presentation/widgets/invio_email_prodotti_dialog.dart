import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:informatoreMS20/core/models/medico.dart';
import 'package:informatoreMS20/presentation/providers/medici_provider.dart';

/// Apre il dialogo di invio email degli articoli selezionati.
///
/// Restituisce l'email del destinatario confermata, oppure null se si annulla.
/// Per ora il chiamante non la usa per spedire: mostra soltanto che la posta
/// non è ancora configurata.
Future<String?> mostraInvioEmailProdotti(
  BuildContext context, {
  required int quantita,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => InvioEmailProdottiDialog(quantita: quantita),
  );
}

/// Chiede **prima il medico** (facoltativo) e l'email del destinatario.
///
/// Scegliendo un medico che ha un'email in anagrafica, l'indirizzo viene
/// proposta nel campo; resta modificabile. Senza medico l'email si scrive a
/// mano: nessuno dei due campi è obbligatorio tranne l'email.
class InvioEmailProdottiDialog extends ConsumerStatefulWidget {
  const InvioEmailProdottiDialog({super.key, required this.quantita});

  /// Articoli spuntati nella schermata Prodotti.
  final int quantita;

  @override
  ConsumerState<InvioEmailProdottiDialog> createState() =>
      _InvioEmailProdottiDialogState();
}

class _InvioEmailProdottiDialogState
    extends ConsumerState<InvioEmailProdottiDialog> {
  final TextEditingController _emailCtrl = TextEditingController();

  /// '' = nessun medico (email manuale).
  String _medicoId = '';

  String? _errore;

  /// Nota sotto il selettore: email presa dall'anagrafica oppure assente.
  String? _notaMedico;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  void _selezionaMedico(String? id) {
    final scelto = id ?? '';
    Medico? medico;
    for (final m in ref.read(mediciProvider).valueOrNull ?? const <Medico>[]) {
      if (m.id == scelto) {
        medico = m;
        break;
      }
    }
    final email = medico?.email?.trim() ?? '';

    setState(() {
      _medicoId = scelto;
      _errore = null;
      if (scelto.isEmpty) {
        _notaMedico = null;
      } else if (email.isEmpty) {
        _notaMedico =
            'Questo medico non ha un\'email in anagrafica: inseriscila qui sotto.';
      } else {
        _emailCtrl.text = email;
        _notaMedico =
            'Email presa dall\'anagrafica del medico: puoi modificarla.';
      }
    });
  }

  void _invia() {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty) {
      setState(() => _errore = 'Inserisci l\'email del destinatario.');
      return;
    }
    // Controllo minimo: niente regole elaborate, deve solo somigliare a
    // un'indirizzo. La vera verifica sarà del servizio di posta.
    if (!email.contains('@')) {
      setState(() => _errore = 'Email non valida.');
      return;
    }
    Navigator.pop(context, email);
  }

  @override
  Widget build(BuildContext context) {
    final mediciAsync = ref.watch(mediciProvider);
    final cs = Theme.of(context).colorScheme;

    return AlertDialog(
      title: const Text('Invio email'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.quantita == 0
                ? 'Nessun articolo selezionato.'
                : widget.quantita == 1
                    ? '1 articolo selezionato.'
                    : '${widget.quantita} articoli selezionati.',
            style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          _selettoreMedico(mediciAsync),
          if (_notaMedico != null) ...[
            const SizedBox(height: 6),
            Text(
              _notaMedico!,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
              labelText: 'Email destinatario',
              hintText: 'nome@esempio.it',
              prefixIcon: const Icon(Icons.alternate_email_rounded),
              errorText: _errore,
            ),
            onChanged: (_) {
              if (_errore != null) setState(() => _errore = null);
            },
            onSubmitted: (_) => _invia(),
          ),
          const SizedBox(height: 8),
          Text(
            'Puoi scrivere l\'email anche senza scegliere un medico.',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annulla'),
        ),
        FilledButton(
          onPressed: _invia,
          child: const Text('Invia'),
        ),
      ],
    );
  }

  Widget _selettoreMedico(AsyncValue<List<Medico>> mediciAsync) {
    return mediciAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: LinearProgressIndicator(),
      ),
      error: (_, _) => Text(
        'Medici non disponibili: puoi scrivere l\'email a mano.',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.error,
        ),
      ),
      data: (medici) {
        final ordinati = [...medici]
          ..sort(
            (a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()),
          );
        return DropdownButtonFormField<String>(
          initialValue: _medicoId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Medico (facoltativo)',
            isDense: true,
          ),
          items: [
            const DropdownMenuItem(
              value: '',
              child: Text('Nessun medico (email manuale)'),
            ),
            for (final m in ordinati)
              DropdownMenuItem(
                value: m.id,
                child: Text(
                  m.nome,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _selezionaMedico,
        );
      },
    );
  }
}
