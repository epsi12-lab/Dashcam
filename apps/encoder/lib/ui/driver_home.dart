import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'change_password_page.dart';
import 'palette.dart';
import 'recorder_page.dart';

/// Écran du conducteur connecté : choix du mot de passe à la première
/// connexion, puis enregistrement.
class DriverHome extends StatefulWidget {
  const DriverHome({super.key});

  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> {
  late Future<bool> _mustChange = _load();

  Future<bool> _load() async {
    final client = Supabase.instance.client;
    try {
      final row = await client
          .from('profiles')
          .select('must_change_password')
          .eq('id', client.auth.currentUser!.id)
          .maybeSingle();
      return row?['must_change_password'] == true;
    } on Exception {
      // Hors ligne, l'enregistrement reste possible : le choix du mot de
      // passe sera demandé à la prochaine ouverture avec du réseau.
      return false;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _mustChange,
    builder: (context, snap) {
      if (!snap.hasData) {
        return const Scaffold(
          backgroundColor: Palette.background,
          body: Center(child: CircularProgressIndicator(color: Palette.teal)),
        );
      }
      if (snap.data!) {
        return ChangePasswordPage(
          onChanged: () => setState(() => _mustChange = _load()),
        );
      }
      return const RecorderPage();
    },
  );
}
