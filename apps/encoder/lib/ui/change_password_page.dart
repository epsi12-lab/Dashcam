import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../password_rules.dart';
import 'app_logo.dart';
import 'palette.dart';

/// Première connexion d'un conducteur créé par son assureur : le mot de
/// passe temporaire doit être remplacé avant d'enregistrer.
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({super.key, required this.onChanged});

  /// Appelé une fois le nouveau mot de passe enregistré.
  final VoidCallback onChanged;

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _loading = false;
  bool _show = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final problem = checkNewPassword(_password.text, _confirmation.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // La base lève l'obligation dès que le mot de passe change.
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: _password.text),
      );
      widget.onChanged();
    } on AuthException catch (e) {
      _error = e.code == 'same_password'
          ? 'Choisissez un mot de passe différent du mot de passe temporaire.'
          : 'Mot de passe refusé. Choisissez-en un plus robuste.';
    } on Exception {
      _error = 'Enregistrement impossible. Vérifiez votre réseau.';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration field(String label) => InputDecoration(
      labelText: label,
      prefixIcon: const Icon(Icons.lock_outline, color: Palette.muted),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      suffixIcon: IconButton(
        tooltip: _show ? 'Masquer le mot de passe' : 'Afficher le mot de passe',
        icon: Icon(
          _show ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        ),
        onPressed: () => setState(() => _show = !_show),
      ),
    );

    return Scaffold(
      backgroundColor: Palette.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 40, 20, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: AppLogo(size: 57)),
                  const SizedBox(height: 20),
                  const Text(
                    'Choisissez votre mot de passe',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: Palette.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Votre assureur vous a remis un mot de passe temporaire. '
                    'Remplacez-le avant votre premier trajet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: Palette.muted,
                    ),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _password,
                    obscureText: !_show,
                    autofillHints: const [AutofillHints.newPassword],
                    decoration: field('Nouveau mot de passe'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _confirmation,
                    obscureText: !_show,
                    decoration: field('Confirmer le mot de passe'),
                    onSubmitted: (_) => _save(),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Au moins $minPasswordLength caractères.',
                    style: TextStyle(fontSize: 12, color: Palette.muted),
                  ),
                  const SizedBox(height: 16),
                  if (_error != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Palette.errorBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Palette.errorFg,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  FilledButton(
                    onPressed: _loading ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: Palette.teal,
                      minimumSize: const Size.fromHeight(50),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(_loading ? 'Enregistrement…' : 'Enregistrer'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _loading
                        ? null
                        : Supabase.instance.client.auth.signOut,
                    child: const Text('Se déconnecter'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
