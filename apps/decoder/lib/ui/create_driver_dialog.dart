import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../driver_accounts.dart';
import 'palette.dart';

/// Création d'un compte conducteur par l'agent.
///
/// Le mot de passe temporaire n'est affiché qu'une fois : l'agent le
/// transmet au conducteur, qui doit le changer à sa première connexion.
class CreateDriverDialog extends StatefulWidget {
  const CreateDriverDialog({super.key, this.create = createDriver});

  /// Injectable pour les tests.
  final Future<CreatedDriver> Function(String email) create;

  @override
  State<CreateDriverDialog> createState() => _CreateDriverDialogState();
}

class _CreateDriverDialogState extends State<CreateDriverDialog> {
  final _email = TextEditingController();
  bool _loading = false;
  String? _error;
  CreatedDriver? _created;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final created = await widget.create(_email.text.trim());
      if (mounted) setState(() => _created = created);
    } on DriverAccountException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final created = _created;
    return AlertDialog(
      title: Text(created == null ? 'Ajouter un conducteur' : 'Compte créé'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: created == null ? _form() : _result(created),
      ),
      actions: created == null
          ? [
              TextButton(
                onPressed: _loading ? null : () => Navigator.pop(context),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: _loading ? null : _submit,
                style: FilledButton.styleFrom(backgroundColor: Palette.teal),
                child: Text(_loading ? 'Création…' : 'Créer le compte'),
              ),
            ]
          : [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(backgroundColor: Palette.teal),
                child: const Text('Terminé'),
              ),
            ],
    );
  }

  Widget _form() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Le conducteur est rattaché à votre compagnie. Un mot de passe '
        'temporaire est généré ; il devra le changer à sa première connexion.',
        style: TextStyle(fontSize: 14, height: 1.45, color: Palette.body),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _email,
        autofocus: true,
        enabled: !_loading,
        keyboardType: TextInputType.emailAddress,
        decoration: const InputDecoration(
          labelText: 'Email du conducteur',
          prefixIcon: Icon(Icons.mail_outline),
          border: OutlineInputBorder(),
        ),
        onSubmitted: (_) => _submit(),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Palette.errorBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            _error!,
            style: const TextStyle(fontSize: 13, color: Palette.errorFg),
          ),
        ),
      ],
    ],
  );

  Widget _result(CreatedDriver created) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        created.email,
        style: const TextStyle(fontSize: 14, color: Palette.body),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: BoxDecoration(
          color: Palette.panel,
          border: Border.all(color: Palette.border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Expanded(
              child: SelectableText(
                created.temporaryPassword,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Palette.ink,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Copier le mot de passe',
              icon: const Icon(Icons.copy),
              onPressed: () => Clipboard.setData(
                ClipboardData(text: created.temporaryPassword),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Palette.warnBg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text(
          'Ce mot de passe ne sera plus affiché. Transmettez-le au conducteur '
          'par un canal sûr ; il le changera à sa première connexion.',
          style: TextStyle(fontSize: 13, height: 1.4, color: Palette.warnFg),
        ),
      ),
    ],
  );
}
